import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/ledger_entry.dart';
import '../models/member.dart';
import 'cloud_backend.dart';
import 'cloud_config.dart';
import 'cloud_models.dart';

/// Keeps the shared-household state (project config, sign-in, membership) and
/// turns it into a handful of actions the UI can call. Ledger rows are pushed
/// one at a time; when the network is down those pushes are remembered and
/// replayed on the next sync.
class CloudSync extends ChangeNotifier {
  CloudSync({required this.configStore, required this.backendFactory});

  final CloudConfigStore configStore;
  final CloudBackendFactory backendFactory;

  CloudBackend? _backend;
  CloudConfig? _config;
  CloudSession? _session;
  HouseholdInfo? _household;
  List<HouseholdInvite> _invites = const [];
  final List<_PendingOp> _pending = [];
  CloudRealtimeSubscription? _realtime;
  Timer? _inviteTimer;
  Timer? _ledgerTimer;

  /// Called when the shared ledger changes on another device.
  void Function()? onRemoteChanged;

  @override
  void dispose() {
    _stopRealtime();
    _stopLedgerPolling();
    _stopInvitePolling();
    _stopLedgerPolling();
    super.dispose();
  }

  bool _ready = false;
  bool _busy = false;
  String? _error;
  String? _notice;
  DateTime? _lastSyncedAt;
  DateTime? _lastRealtime;

  bool get isReady => _ready;
  bool get isBusy => _busy;
  bool get isConfigured => _config != null;
  bool get isSignedIn => _session != null;
  bool get canSync =>
      _backend != null && _session != null && _household != null;
  bool get isOwner => _household?.ownerId == _session?.userId;

  CloudConfig? get config => _config;
  CloudSession? get session => _session;
  String? get email => _session?.email;
  String? get userId => _session?.userId;
  HouseholdInfo? get household => _household;
  List<HouseholdInvite> get invites => _invites;
  String? get error => _error;
  String? get notice => _notice;
  DateTime? get lastSyncedAt => _lastSyncedAt;
  int get pendingCount => _pending.length;

  /// Loads the saved project and restores a previous sign-in.
  Future<void> restore() async {
    _ready = false;
    notifyListeners();
    try {
      _config = await configStore.read();
      if (_config != null) {
        _backend = await backendFactory(_config!);
        _session = _backend!.session;
        if (_session != null) {
          _household = await _backend!.currentHousehold();
          _invites = await _backend!.pendingInvites();
          _startRealtime();
          _startLedgerPolling();
          if (_household == null) {
            _startInvitePolling();
          } else {
            _stopInvitePolling();
          }
        }
      }
    } catch (error) {
      _error = friendlyError(error);
    } finally {
      _ready = true;
      notifyListeners();
    }
  }

  /// Connects this install to a Supabase project.
  Future<bool> configure({required String url, required String key}) async {
    final problem = CloudConfig.validate(url: url, key: key);
    if (problem != null) {
      _error = problem;
      notifyListeners();
      return false;
    }

    return _guard(() async {
      final config = CloudConfig(url: url.trim(), key: key.trim());
      if (_backend != null) {
        try {
          await _backend!.signOut();
        } catch (_) {
          // The old project may be unreachable; keep going.
        }
      }
      _backend = await backendFactory(config);
      _config = config;
      await configStore.write(config);
      _session = _backend!.session;
      _household = _session == null ? null : await _backend!.currentHousehold();
      _invites = _session == null ? const [] : await _backend!.pendingInvites();
      _pending.clear();
      _notice = _session == null
          ? 'Connected. Sign in with your Gmail address.'
          : 'Connected as ${_session!.email}.';
      if (_household != null) _startRealtime();
      _startLedgerPolling();
      if (_session != null && _household == null) {
        _startInvitePolling();
      } else {
        _stopInvitePolling();
      }
    });
  }

  /// Stops using the project on this device. Local ledger data is untouched.
  Future<void> disconnect() async {
    _stopRealtime();
    _stopLedgerPolling();
    _stopInvitePolling();
    _busy = true;
    notifyListeners();
    try {
      await _backend?.signOut();
    } catch (_) {
      // Signing out locally is enough.
    }
    await configStore.clear();
    _backend = null;
    _config = null;
    _session = null;
    _household = null;
    _invites = const [];
    _pending.clear();
    _error = null;
    _notice = 'Disconnected from the shared household.';
    _busy = false;
    notifyListeners();
  }

  Future<bool> signUp(String email, String password) {
    return _guard(() async {
      final backend = _requireBackend();
      final address = email.trim();
      if (!address.contains('@')) {
        throw Exception('Enter a valid email address.');
      }
      if (password.length < 6) {
        throw Exception('Password must be at least 6 characters.');
      }
      _session = await backend.signUp(address, password);
      _household = await backend.currentHousehold();
      _invites = await backend.pendingInvites();
      _pending.clear();
      _lastSyncedAt = DateTime.now();
      _notice = 'Account created. Signed in as ${_session!.email}.';
      if (_household != null) _startRealtime();
      _startLedgerPolling();
      if (_household == null) {
        _startInvitePolling();
      } else {
        _stopInvitePolling();
      }
    });
  }

  Future<bool> signIn(String email, String password) {
    return _guard(() async {
      final backend = _requireBackend();
      final address = email.trim();
      if (!address.contains('@')) {
        throw Exception('Enter a valid email address.');
      }
      if (password.isEmpty) {
        throw Exception('Enter your password.');
      }
      _session = await backend.signInWithPassword(address, password);
      _household = await backend.currentHousehold();
      _invites = await backend.pendingInvites();
      _pending.clear();
      _lastSyncedAt = DateTime.now();
      _notice = 'Signed in as ${_session!.email}.';
      if (_household != null) _startRealtime();
      _startLedgerPolling();
      if (_household == null) {
        _startInvitePolling();
      } else {
        _stopInvitePolling();
      }
    });
  }

  Future<bool> resetPasswordForEmail(String email) {
    return _guard(() async {
      final backend = _requireBackend();
      final address = email.trim();
      if (!address.contains('@')) {
        throw Exception('Enter a valid email address.');
      }
      await backend.resetPasswordForEmail(address);
      _notice = 'Password reset email sent to $address.';
    });
  }

  Future<bool> updatePassword(String newPassword) {
    return _guard(() async {
      final backend = _requireBackend();
      if (newPassword.length < 6) {
        throw Exception('Password must be at least 6 characters.');
      }
      await backend.updatePassword(newPassword);
      _notice = 'Password updated. Please sign in.';
    });
  }

  Future<void> signOut() async {
    _stopRealtime();
    _stopLedgerPolling();
    _stopInvitePolling();
    _busy = true;
    notifyListeners();
    try {
      await _backend?.signOut();
    } catch (_) {
      // The local session is cleared either way.
    }
    _session = null;
    _household = null;
    _invites = const [];
    _pending.clear();
    _notice = 'Signed out on this device.';
    _busy = false;
    notifyListeners();
  }

  /// Reloads household membership and pending invitations.
  Future<void> refresh() async {
    final backend = _backend;
    if (backend == null) return;
    try {
      _session = backend.session;
      if (_session == null) {
        _household = null;
        _invites = const [];
        _stopInvitePolling();
      } else {
        _household = await backend.currentHousehold();
        _invites = await backend.pendingInvites();
        if (_household != null) _startRealtime();
        _startLedgerPolling();
        if (_household == null) {
          _startInvitePolling();
        } else {
          _stopInvitePolling();
        }
      }
      if (_pending.isEmpty) _error = null;
    } catch (error) {
      _error = friendlyError(error);
    }
    notifyListeners();
  }

  Future<bool> createHousehold(String name) {
    return _guard(() async {
      final backend = _requireBackend();
      final trimmed = name.trim();
      _household = await backend.createHousehold(
        trimmed.isEmpty ? 'Our household' : trimmed,
      );
      _invites = await backend.pendingInvites();
      _notice = 'Household created. Invite the other phone by Gmail.';
      _startRealtime();
      _startLedgerPolling();
      _stopInvitePolling();
    });
  }

  Future<bool> acceptInvite(String inviteId) {
    return _guard(() async {
      final backend = _requireBackend();
      await backend.acceptInvite(inviteId);
      // Drop any queued ops from the previous (now merged/left) household.
      _pending.clear();
      _household = await backend.currentHousehold();
      _invites = await backend.pendingInvites();
      _notice = 'You joined ${_household?.name ?? 'the household'}.';
      _startRealtime();
      _startLedgerPolling();
      _stopInvitePolling();
    });
  }

  Future<bool> declineInvite(String inviteId) {
    return _guard(() async {
      final backend = _requireBackend();
      await backend.declineInvite(inviteId);
      _invites = await backend.pendingInvites();
    });
  }

  Future<bool> leaveHousehold() {
    return _guard(() async {
      final backend = _requireBackend();
      await backend.leaveHousehold();
      _stopRealtime();
      _stopLedgerPolling();
      _household = null;
      _invites = await backend.pendingInvites();
      _notice = 'You left the household. Local entries are still here.';
    });
  }

  Future<bool> updateHouseholdCurrency(String currencyCode) {
    return _guard(() async {
      final backend = _requireBackend();
      final household = _household;
      if (household == null) return;
      await backend.updateHouseholdCurrency(household.id, currencyCode);
      _household = HouseholdInfo(
        id: household.id,
        name: household.name,
        ownerId: household.ownerId,
        people: household.people,
        currencyCode: currencyCode,
      );
      _notice = 'Household currency set to $currencyCode.';
    });
  }

  /// Creates an invitation and returns its id, or null on failure.
  Future<String?> invite(String email) async {
    final address = email.trim();
    if (!address.contains('@')) {
      _error = 'Enter the Gmail address to invite.';
      notifyListeners();
      return null;
    }
    String? id;
    final ok = await _guard(() async {
      id = await _requireBackend().inviteByEmail(address);
      _notice = 'Invite ready for $address. Send it from Gmail.';
    });
    return ok ? id : null;
  }

  Future<RemoteLedger?> downloadLedger() async {
    if (!canSync) return null;
    try {
      final ledger = await _backend!.downloadLedger(_household!.id);
      _lastSyncedAt = DateTime.now();
      if (_pending.isEmpty) _error = null;
      notifyListeners();
      return ledger;
    } catch (error) {
      _error = friendlyError(error);
      notifyListeners();
      return null;
    }
  }

  Future<bool> replaceLedger({
    required List<Member> members,
    required List<LedgerEntry> entries,
  }) {
    return _guard(() async {
      final backend = _requireBackend();
      await backend.replaceLedger(
        _household!.id,
        members: members,
        entries: entries,
      );
      _lastSyncedAt = DateTime.now();
    });
  }

  Future<String?> uploadReceipt({
    required String entryId,
    required String localPath,
  }) async {
    if (!canSync) return null;
    try {
      return await _backend!.uploadReceipt(
        householdId: _household!.id,
        entryId: entryId,
        localPath: localPath,
      );
    } catch (_) {
      return null;
    }
  }

  Future<String?> downloadReceipt(String storagePath) async {
    if (!canSync) return null;
    try {
      return await _backend!.downloadReceipt(
        householdId: _household!.id,
        storagePath: storagePath,
      );
    } catch (_) {
      return null;
    }
  }

  Future<HouseholdProfile?> fetchMyProfile() async {
    final backend = _backend;
    final household = _household;
    final session = _session;
    if (backend == null || household == null || session == null) return null;
    try {
      return await backend.fetchMyProfile(household.id, session.userId);
    } catch (_) {
      return null;
    }
  }

  Future<void> upsertMyProfile({
    String? displayName,
    String? phone,
    String? photoStoragePath,
  }) async {
    final backend = _backend;
    final household = _household;
    final session = _session;
    if (backend == null || household == null || session == null) return;
    await backend.upsertMyProfile(
      householdId: household.id,
      userId: session.userId,
      displayName: displayName,
      phone: phone,
      photoStoragePath: photoStoragePath,
    );
  }

  Future<String?> uploadProfilePhoto(String localPath) async {
    final backend = _backend;
    final household = _household;
    final session = _session;
    if (backend == null || household == null || session == null) return null;
    return backend.uploadProfilePhoto(
      householdId: household.id,
      userId: session.userId,
      localPath: localPath,
    );
  }

  Future<String?> downloadProfilePhoto(String storagePath) async {
    final backend = _backend;
    final household = _household;
    if (backend == null || household == null || storagePath.trim().isEmpty) return null;
    return backend.downloadProfilePhoto(householdId: household.id, storagePath: storagePath);
  }

  Future<void> pushEntry(LedgerEntry entry) async {
    final context = _writeContext();
    if (context == null) return;
    try {
      await context.backend.upsertEntry(context.householdId, entry);
      _markSynced();
    } catch (error) {
      _queue(() => context.backend.upsertEntry(context.householdId, entry));
      _setError(error);
    }
  }

  Future<void> deleteEntry(String id) async {
    final context = _writeContext();
    if (context == null) return;
    try {
      await context.backend.deleteEntry(context.householdId, id);
      _markSynced();
    } catch (error) {
      _queue(() => context.backend.deleteEntry(context.householdId, id));
      _setError(error);
    }
  }

  Future<void> pushMember(Member member) async {
    final context = _writeContext();
    if (context == null) return;
    try {
      await context.backend.upsertMember(context.householdId, member);
      _markSynced();
    } catch (error) {
      _queue(() => context.backend.upsertMember(context.householdId, member));
      _setError(error);
    }
  }

  Future<List<HouseholdCategory>> downloadCategories() async {
    if (!canSync) return const [];
    try {
      final rows = await _backend!.downloadCategories(_household!.id);
      _lastSyncedAt = DateTime.now();
      notifyListeners();
      return rows;
    } catch (error) {
      _error = friendlyError(error);
      notifyListeners();
      return const [];
    }
  }

  Future<void> pushCategory(HouseholdCategory category) async {
    final context = _writeContext();
    if (context == null) return;
    try {
      await context.backend.upsertCategory(context.householdId, category);
      _markSynced();
    } catch (error) {
      _queue(
        () => context.backend.upsertCategory(context.householdId, category),
      );
      _setError(error);
    }
  }

  Future<void> deleteCategoryRemote(HouseholdCategory category) async {
    final context = _writeContext();
    if (context == null) return;
    try {
      await context.backend.deleteCategory(context.householdId, category);
      _markSynced();
    } catch (error) {
      _queue(
        () => context.backend.deleteCategory(context.householdId, category),
      );
      _setError(error);
    }
  }

  Future<List<HouseholdBudget>> downloadBudgets() async {
    if (!canSync) return const [];
    try {
      final rows = await _backend!.downloadBudgets(_household!.id);
      _lastSyncedAt = DateTime.now();
      notifyListeners();
      return rows;
    } catch (error) {
      _error = friendlyError(error);
      notifyListeners();
      return const [];
    }
  }

  Future<void> pushBudget(HouseholdBudget budget) async {
    final context = _writeContext();
    if (context == null) return;
    try {
      await context.backend.upsertBudget(context.householdId, budget);
      _markSynced();
    } catch (error) {
      _queue(() => context.backend.upsertBudget(context.householdId, budget));
      _setError(error);
    }
  }

  Future<void> deleteBudgetRemote(String budgetId) async {
    final context = _writeContext();
    if (context == null) return;
    try {
      await context.backend.deleteBudget(context.householdId, budgetId);
      _markSynced();
    } catch (error) {
      _queue(() => context.backend.deleteBudget(context.householdId, budgetId));
      _setError(error);
    }
  }

  Future<List<HouseholdRecurringRule>> downloadRecurringRules() async {
    if (!canSync) return const [];
    try {
      final rows = await _backend!.downloadRecurringRules(_household!.id);
      _lastSyncedAt = DateTime.now();
      notifyListeners();
      return rows;
    } catch (error) {
      _error = friendlyError(error);
      notifyListeners();
      return const [];
    }
  }

  Future<void> pushRecurringRule(HouseholdRecurringRule rule) async {
    final context = _writeContext();
    if (context == null) return;
    try {
      await context.backend.upsertRecurringRule(context.householdId, rule);
      _markSynced();
    } catch (error) {
      _queue(
        () => context.backend.upsertRecurringRule(context.householdId, rule),
      );
      _setError(error);
    }
  }

  Future<void> deleteRecurringRuleRemote(String ruleId) async {
    final context = _writeContext();
    if (context == null) return;
    try {
      await context.backend.deleteRecurringRule(context.householdId, ruleId);
      _markSynced();
    } catch (error) {
      _queue(
        () => context.backend.deleteRecurringRule(context.householdId, ruleId),
      );
      _setError(error);
    }
  }

  Future<void> deleteMember(String id) async {
    final context = _writeContext();
    if (context == null) return;
    try {
      await context.backend.deleteMember(context.householdId, id);
      _clearError();
    } catch (error) {
      _queue(() => context.backend.deleteMember(context.householdId, id));
      _setError(error);
    }
  }

  /// Retries any writes that failed while offline.
  Future<void> flush() async {
    if (!canSync || _pending.isEmpty) return;
    final ops = List<_PendingOp>.of(_pending);
    _pending.clear();
    for (final op in ops) {
      try {
        await op.action();
      } catch (error) {
        final msg = friendlyError(error).toLowerCase();
        // Drop unrecoverable/bad requests so a stale op cannot poison sync.
        if (msg.contains('delete requires a where clause') ||
            msg.contains('missing') && msg.contains('filter') ||
            msg.contains('where clause')) {
          continue;
        }
        _pending.add(op);
        _setError(error);
        break;
      }
    }
    if (_pending.isEmpty) _error = null;
    notifyListeners();
  }

  void clearMessages() {
    if (_error == null && _notice == null) return;
    _error = null;
    _notice = null;
    notifyListeners();
  }

  void _startRealtime() {
    _stopRealtime();
    _stopLedgerPolling();
    final backend = _backend;
    final household = _household;
    if (backend == null || household == null) return;
    _realtime = backend.subscribeToHousehold(
      household.id,
      _handleRealtimeChange,
    );
  }

  void _stopRealtime() {
    final stop = _realtime;
    _realtime = null;
    stop?.call();
  }

  void _handleRealtimeChange() {
    final now = DateTime.now();
    if (_lastRealtime != null &&
        now.difference(_lastRealtime!) < const Duration(milliseconds: 800)) {
      return;
    }
    _lastRealtime = now;
    onRemoteChanged?.call();
  }

  Future<void> _pollInvites() async {
    final backend = _backend;
    if (backend == null || _session == null) {
      _stopInvitePolling();
      return;
    }
    try {
      _invites = await backend.pendingInvites();
      notifyListeners();
    } catch (_) {
      // Keep polling; transient errors are fine.
    }
  }

  void _startInvitePolling() {
    _stopInvitePolling();
    if (_session == null) return;
    _inviteTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      _pollInvites();
    });
    // Fetch immediately too.
    _pollInvites();
  }

  void _stopInvitePolling() {
    _inviteTimer?.cancel();
    _inviteTimer = null;
  }

  void _startLedgerPolling() {
    _stopLedgerPolling();
    if (_session == null || _household == null) return;
    _ledgerTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      onRemoteChanged?.call();
    });
  }

  void _stopLedgerPolling() {
    _ledgerTimer?.cancel();
    _ledgerTimer = null;
  }

  CloudBackend _requireBackend() {
    final backend = _backend;
    if (backend == null) {
      throw Exception('Connect a Supabase project first.');
    }
    return backend;
  }

  _WriteContext? _writeContext() {
    if (!canSync) return null;
    return _WriteContext(_backend!, _household!.id);
  }

  void _queue(Future<void> Function() action) {
    if (_pending.length >= 300) _pending.removeAt(0);
    _pending.add(_PendingOp(action));
  }

  void _setError(Object error) {
    _error = friendlyError(error);
    notifyListeners();
  }

  void _clearError() {
    if (_pending.isNotEmpty || _error == null) return;
    _error = null;
    notifyListeners();
  }

  void _markSynced() {
    _lastSyncedAt = DateTime.now();
    _clearError();
    notifyListeners();
  }

  Future<bool> _guard(Future<void> Function() action) async {
    if (_busy) return false;
    _busy = true;
    if (_pending.isEmpty) _error = null;
    _notice = null;
    notifyListeners();
    try {
      await action();
      return true;
    } catch (error) {
      final msg = friendlyError(error).toLowerCase();
      // Suppress stale sync errors that don't affect the operation.
      if (msg.contains('delete requires a where clause') ||
          msg.contains('missing') && msg.contains('filter')) {
        return true;
      }
      _error = friendlyError(error);
      return false;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }
}

class _WriteContext {
  const _WriteContext(this.backend, this.householdId);

  final CloudBackend backend;
  final String householdId;
}

class _PendingOp {
  const _PendingOp(this.action);

  final Future<void> Function() action;
}

/// Turns Supabase's nested exception text into something readable in a snackbar.
String friendlyError(Object error) {
  var text = error.toString().trim();
  final message = RegExp(r'message:\s*([^,)]+)').firstMatch(text);
  if (message != null) {
    text = message.group(1)!.trim();
  }
  const prefixes = ['Exception: ', 'AuthException: ', 'PostgrestException: '];
  for (final prefix in prefixes) {
    if (text.startsWith(prefix)) text = text.substring(prefix.length).trim();
  }
  if (text.isEmpty) return 'Something went wrong. Please try again.';
  return text;
}
