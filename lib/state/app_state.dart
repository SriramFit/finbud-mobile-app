import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../theme/app_theme.dart';

import '../cloud/cloud_models.dart';
import '../cloud/cloud_sync.dart';
import '../data/app_database.dart';
import '../data/category_store.dart';
import '../data/ledger_store.dart';
import '../services/app_lock_service.dart';
import '../services/budget_service.dart';
import '../services/goal_service.dart';
import '../services/category_service.dart';
import '../services/csv_import_service.dart';
import '../services/notification_service.dart';
import '../services/recurring_service.dart';
import '../services/reminder_service.dart';
import '../services/backup_service.dart';
import '../data/sample_data.dart';
import '../domain/ledger_math.dart';
import '../models/bill_reminder.dart';
import '../models/budget.dart';
import '../models/ledger_entry.dart';
import '../models/member.dart';
import '../models/month_summary.dart';
import '../models/recurring_rule.dart';
import '../models/savings_goal.dart';
import '../utils/dates.dart';
import '../utils/money.dart';

class AppState extends ChangeNotifier {
  AppState(
    this._repository, {
    this.cloud,
    CategoryStore? categoryStore,
    BudgetService? budgetService,
    RecurringService? recurringService,
    GoalService? goalService,
  }) : _categoryService = CategoryService(categoryStore ?? CategoryStore()),
       _budgetService = budgetService ?? const BudgetService(),
       _recurringService = recurringService ?? const RecurringService(),
       _goalService = goalService ?? GoalService() {
    cloud?.addListener(notifyListeners);
    cloud?.onRemoteChanged = () => unawaited(_refreshFromCloudDebounced());
  }

  final LedgerStore _repository;
  final CategoryService _categoryService;
  final ReminderService _reminderService = const ReminderService();
  final BudgetService _budgetService;
  final RecurringService _recurringService;
  final GoalService _goalService;

  /// Shared-household connection, when one is available. Tests and offline
  /// installs leave this null.
  final CloudSync? cloud;

  bool _cloudRefreshing = false;
  bool _cloudRefreshQueued = false;
  bool _suppressRemoteRefresh = false;

  @override
  void dispose() {
    cloud?.removeListener(notifyListeners);
    super.dispose();
  }

  List<Member> _members = const [];
  List<LedgerEntry> _entries = const [];
  List<BillReminder> _billReminders = const [];
  List<Budget> _budgets = const [];
  List<RecurringRule> _recurringRules = const [];
  List<SavingsGoal> _goals = const [];
  MonthKey _month = MonthKey.current();
  String? _memberFilter;
  bool _loading = true;
  String? _error;
  bool _needsQuickSetup = false;
  bool _quickSetupIsNewUser = false;
  ThemeMode _themeMode = ThemeMode.system;
  String _currencyCode = 'CAD';
  String? _profileName;
  String? _profilePhone;
  String? _profilePhotoPath;
  String? _profilePhotoStoragePath;

  bool get isLoading => _loading;
  bool get needsQuickSetup => _needsQuickSetup;
  bool get quickSetupIsNewUser => _quickSetupIsNewUser;
  String? get error => _error;
  ThemeMode get themeMode => _themeMode;
  String get currencyCode => _currencyCode;
  String? get profileName => _profileName;
  String? get profilePhone => _profilePhone;
  String? get profilePhotoPath => _profilePhotoPath;
  String? get profilePhotoStoragePath => _profilePhotoStoragePath;
  List<Member> get members => _members;
  List<LedgerEntry> get entries => _entries;
  List<BillReminder> get billReminders => _billReminders;
  List<Budget> get budgets => _budgets;
  List<RecurringRule> get recurringRules => _recurringRules;
  List<SavingsGoal> get goals => _goals;
  MonthKey get month => _month;
  String? get memberFilter => _memberFilter;
  bool get isFiltered => _memberFilter != null;

  List<String> get customExpenseCategories =>
      _categoryService.customExpenseCategories;
  List<String> get customIncomeCategories =>
      _categoryService.customIncomeCategories;
  List<String> get customCardPaymentCategories =>
      _categoryService.customCardPaymentCategories;

  List<String> categoriesFor({
    required bool income,
    required bool cardPayment,
  }) =>
      _categoryService.categoriesFor(income: income, cardPayment: cardPayment);

  MonthView get view => LedgerMath.buildMonthView(
    members: _members,
    entries: _entries,
    month: _month,
    memberId: _memberFilter,
  );

  Member? memberById(String? id) {
    if (id == null) return null;
    for (final member in _members) {
      if (member.id == id) return member;
    }
    return null;
  }

  String? get filterName => memberById(_memberFilter)?.name;

  /// Six months ending with the selected month, oldest first.
  List<MonthView> get trend {
    final months = <MonthView>[];
    for (var offset = 5; offset >= 0; offset--) {
      var key = _month;
      for (var step = 0; step < offset; step++) {
        key = key.previous;
      }
      months.add(
        LedgerMath.buildMonthView(
          members: _members,
          entries: _entries,
          month: key,
          memberId: _memberFilter,
        ),
      );
    }
    return months;
  }

  static const _themeModeKey = 'theme_mode';
  static const _currencyKey = 'app_currency_code';
  static const _lastSignedInUserIdKey = 'last_signed_in_user_id';
  static const _lastHouseholdIdKey = 'last_household_id';

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    _themeMode = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeModeKey, mode.name);
  }

  Future<void> _loadCurrency() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getString(_currencyKey);
      if (stored != null && stored.isNotEmpty) {
        _currencyCode = stored;
      }
    } catch (_) {}
    CurrencyConfig.setCode(_currencyCode);
  }

  Future<void> setCurrencyCode(String code) async {
    if (_currencyCode == code) return;
    _currencyCode = code;
    CurrencyConfig.setCode(code);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_currencyKey, code);
    final cloud = this.cloud;
    if (cloud != null && cloud.canSync) {
      try {
        await cloud.updateHouseholdCurrency(code);
      } catch (_) {}
    }
  }

  Future<void> _loadThemeMode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      switch (prefs.getString(_themeModeKey)) {
        case 'light':
          _themeMode = ThemeMode.light;
          break;
        case 'dark':
          _themeMode = ThemeMode.dark;
          break;
        default:
          _themeMode = ThemeMode.system;
      }
    } catch (_) {
      _themeMode = ThemeMode.system;
    }
  }

  Future<void> load() async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      await _loadThemeMode();
      await _loadCurrency();
      // Load local data first so an unavailable cloud or a failed earlier
      // upload cannot erase entries that are still waiting on this device.
      _members = await _repository.loadMembers();
      _entries = await _repository.loadEntries();
      await _categoryService.load();
      await loadBudgets();
      await loadRecurringRules();
      await materializeDueRecurring();

      final cloud = this.cloud;
      if (cloud != null && cloud.canSync) {
        await cloud.flush();
        final remote = await cloud.downloadLedger();
        if (remote != null) {
          if (remote.members.isEmpty) {
            if (_members.isNotEmpty) {
              await cloud.replaceLedger(members: _members, entries: _entries);
            }
          } else {
            final remoteMemberIds = {
              for (final member in remote.members) member.id,
            };
            final localOnlyMembers = _members
                .where((member) => !remoteMemberIds.contains(member.id))
                .toList();
            final mergedMembers = [...remote.members, ...localOnlyMembers];

            final remoteEntryIds = {
              for (final entry in remote.entries) entry.id,
            };
            final localOnlyEntries = _entries
                .where((entry) => !remoteEntryIds.contains(entry.id))
                .toList();
            final mergedEntries = [...remote.entries, ...localOnlyEntries];

            await _repository.replaceEverything(
              members: mergedMembers,
              entries: mergedEntries,
            );
            _members = await _repository.loadMembers();
            _entries = await _repository.loadEntries();

            // The in-memory retry queue does not survive a restart. Requeue
            // local-only data once during startup after restoring parent rows.
            if (cloud.pendingCount == 0) {
              for (final member in localOnlyMembers) {
                await cloud.pushMember(member);
              }
              for (final entry in localOnlyEntries) {
                await cloud.pushEntry(entry);
              }
            }
          }
        }
      }
      await _syncCategoriesFromCloud();
      await _syncBudgetsFromCloud();
      await _syncRecurringRulesFromCloud();
      // Bill reminders are optional and may not be available in test env.
      unawaited(loadBillReminders().catchError((_) {}));
    } catch (error, stack) {
      _error = error.toString();
      debugPrint('Failed to load ledger: $error\n$stack');
    } finally {
      _loading = false;
      try {
        await refreshQuickSetupState();
      } catch (_) {}
      notifyListeners();
    }
  }

  void selectMonth(MonthKey month) {
    if (month == _month) return;
    _month = month;
    notifyListeners();
  }

  void shiftMonth(int delta) {
    _month = delta < 0 ? _month.previous : _month.next;
    notifyListeners();
  }

  void goToCurrentMonth() {
    final current = MonthKey.current();
    if (current == _month) return;
    _month = current;
    notifyListeners();
  }

  void selectMember(String? memberId) {
    _memberFilter = _memberFilter == memberId ? null : memberId;
    if (memberId == null) _memberFilter = null;
    notifyListeners();
  }

  Future<void> saveEntry(LedgerEntry entry) async {
    _suppressRemoteRefresh = true;
    try {
      var toSave = entry;
      final c = cloud;
      if (c != null && c.canSync && entry.receiptPath != null && entry.receiptStoragePath == null) {
        final storagePath = await c.uploadReceipt(entryId: entry.id, localPath: entry.receiptPath!);
        if (storagePath != null) {
          toSave = entry.copyWith(receiptStoragePath: storagePath);
        }
      }
      await _repository.upsertEntry(toSave);
      _entries = await _repository.loadEntries();
      // Jump to the month of the saved entry so the user can see the result.
      _month = MonthKey.of(toSave.date);
      notifyListeners();
      await cloud?.pushEntry(toSave);
      if (toSave.type == EntryType.expense) {
        await _checkBudgetAlerts();
      }
    } catch (error, stack) {
      _error = error.toString();
      // ignore: avoid_print
      print('Failed to save entry: $error\\n$stack');
      rethrow;
    } finally {
      _suppressRemoteRefresh = false;
    }
  }

  Future<void> deleteEntry(String id) async {
    _suppressRemoteRefresh = true;
    try {
      await _repository.deleteEntry(id);
      _entries = await _repository.loadEntries();
      notifyListeners();
      await cloud?.deleteEntry(id);
    } finally {
      _suppressRemoteRefresh = false;
    }
  }

  Future<void> saveMember(Member member) async {
    _suppressRemoteRefresh = true;
    try {
      await _repository.upsertMember(member);
      _members = await _repository.loadMembers();
      notifyListeners();
      await cloud?.pushMember(member);
    } finally {
      _suppressRemoteRefresh = false;
    }
  }

  Future<void> addMember({
    required String name,
    required int colorValue,
    required DateTime openingDate,
    int openingBankCents = 0,
    int openingCardCents = 0,
    String? email,
  }) async {
    final member = Member(
      id: 'member-${DateTime.now().microsecondsSinceEpoch}',
      name: name,
      colorValue: colorValue,
      openingDate: openingDate,
      openingBankCents: openingBankCents,
      openingCardCents: openingCardCents,
      sortOrder: _members.length,
      email: email,
    );
    await saveMember(member);
  }

  Future<void> deleteMember(String id) async {
    if (_members.length <= 1) return;
    await _repository.deleteMember(id);
    if (_memberFilter == id) _memberFilter = null;
    _members = await _repository.loadMembers();
    _entries = await _repository.loadEntries();
    // Also delete bill reminders for this member.
    await _deleteBillRemindersFor(id);
    notifyListeners();
    await cloud?.deleteMember(id);
  }

  // ---- Bill Reminders ----

  Future<void> loadBillReminders() async {
    try {
      final db = await AppDatabase.instance();
      final rows = await db.query(
        'bill_reminders',
        orderBy: 'member_id ASC, bill_type ASC',
      );
      _billReminders = rows.map(BillReminder.fromMap).toList(growable: false);
      notifyListeners();
      // Re-sync alarms on every load so reminders survive reinstalls/reboots.
      await _syncAllBillReminderNotifications();
    } catch (_) {
      _billReminders = const [];
    }
  }

  Future<void> _syncAllBillReminderNotifications() async {
    for (final reminder in _billReminders) {
      await _scheduleReminderNotification(reminder);
    }
  }

  Future<void> _scheduleReminderNotification(BillReminder reminder) async {
    final member = memberById(reminder.memberId);
    await _reminderService.schedule(
      reminder: reminder,
      memberName: member?.name ?? 'Unknown',
    );
  }

  Future<void> saveBillReminder(BillReminder reminder) async {
    try {
      final db = await AppDatabase.instance();
      await db.insert(
        'bill_reminders',
        reminder.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      unawaited(loadBillReminders().catchError((_) {}));
    } catch (_) {
      // Bill reminders may not be available in test environments.
    }
    // Schedule notifications (best-effort, may fail in test env).
    try {
      await _scheduleReminderNotification(reminder);
    } catch (e) {
      debugPrint('Failed to schedule reminder notification: $e');
    }
  }

  Future<void> deleteBillReminder(String id) async {
    try {
      final db = await AppDatabase.instance();
      await db.delete('bill_reminders', where: 'id = ?', whereArgs: [id]);
    } catch (_) {}
    try {
      await _reminderService.cancel(id);
    } catch (_) {}
    unawaited(loadBillReminders().catchError((_) {}));
  }

  Future<void> _deleteBillRemindersFor(String memberId) async {
    final reminders = _billReminders
        .where((r) => r.memberId == memberId)
        .toList();
    for (final r in reminders) {
      await deleteBillReminder(r.id);
    }
  }

  Future<void> markBillPaid(String reminderId) async {
    final reminder = _billReminders
        .where((r) => r.id == reminderId)
        .firstOrNull;
    if (reminder == null) return;
    final now = DateTime.now();
    final updated = reminder.copyWith(lastPaidDate: now, isActive: false);
    await saveBillReminder(updated);
    // Schedule the next cycle (so the following month still reminds).
    try {
      final member = memberById(reminder.memberId);
      final next = _reminderService.nextDueDate(reminder.dueDay, from: now);
      final nextCycle = reminder.copyWith(isActive: true);
      await _reminderService.schedule(
        reminder: nextCycle,
        memberName: member?.name ?? 'Unknown',
      );
      // Keep next due date aligned.
      await NotificationService.instance.scheduleBillReminder(
        baseId: _reminderService.notificationBaseId(reminderId),
        title: '${member?.name ?? 'Unknown'} - ${reminder.billTypeLabel}',
        body:
            'Payment of \$${(reminder.amountCents / 100).toStringAsFixed(2)} is due',
        dueDay: reminder.dueDay,
        dueDate: next,
        payload: 'bill:${reminder.memberId}:${reminder.amountCents}:${reminder.billType}',
      );
    } catch (_) {}
  }

  Future<void> resetBillForNewMonth(String reminderId) async {
    final reminder = _billReminders
        .where((r) => r.id == reminderId)
        .firstOrNull;
    if (reminder == null) return;
    final updated = reminder.copyWith(isActive: true, clearLastPaid: true);
    await saveBillReminder(updated);
  }

  /// Replaces the local data with the spreadsheet's November sample month.
  Future<void> loadSampleMonth() async {
    await _repository.replaceEverything(
      members: SampleData.members(_month),
      entries: SampleData.entries(_month),
    );
    _members = await _repository.loadMembers();
    _entries = await _repository.loadEntries();
    notifyListeners();
    await cloud?.replaceLedger(members: _members, entries: _entries);
  }

  Future<void> clearEntries() async {
    _suppressRemoteRefresh = true;
    try {
      await _repository.clearAll(keepMembers: true);
      _entries = const [];
      notifyListeners();
      final cloud = this.cloud;
      if (cloud != null && cloud.canSync) {
        try {
          await cloud.replaceLedger(members: _members, entries: const []);
        } catch (error) {
          _error = error.toString();
        }
      }
    } finally {
      _suppressRemoteRefresh = false;
    }
  }

  Future<void> eraseEverything() async {
    _suppressRemoteRefresh = true;
    try {
      final cloud = this.cloud;
      if (cloud != null && cloud.canSync) {
        try {
          await cloud.replaceLedger(members: const [], entries: const []);
        } catch (error) {
          _error = error.toString();
        }
      }
      await clearLocalHouseholdData(resetDeviceSettings: false);
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_lastSignedInUserIdKey);
      await prefs.remove(_lastHouseholdIdKey);
      if (cloud != null) {
        await cloud.signOut();
      }
      _loading = false;
      notifyListeners();
    } finally {
      _suppressRemoteRefresh = false;
    }
  }

  /// Starts a clean, separate local ledger for a newly created account/profile.
  Future<void> startFreshForUser({String? email}) async {
    _suppressRemoteRefresh = true;
    try {
      await clearLocalHouseholdData(resetDeviceSettings: true);
      final address = email?.trim();
      if (address != null && address.isNotEmpty) {
        await addMember(
          name: address.split('@').first,
          colorValue: 0xFF7C5CE0,
          openingDate: _month.start,
          email: address,
        );
      }
      await _recordSignedInContext();
      await refreshQuickSetupState(isNewUser: true);
      notifyListeners();
    } finally {
      _suppressRemoteRefresh = false;
    }
  }

  /// Prepares local state for a signed-in account. If they belong to a shared
  /// household, pull it. Otherwise ensure a separate local ledger for this
  /// account (avoids showing another account's local data on the same device).
  Future<void> prepareForSignedInUser({String? email}) async {
    final cloud = this.cloud;
    final prefs = await SharedPreferences.getInstance();
    final lastUserId = prefs.getString(_lastSignedInUserIdKey);
    final lastHouseholdId = prefs.getString(_lastHouseholdIdKey);
    final currentUserId = cloud?.userId;
    final currentHouseholdId = cloud?.household?.id;

    final switchedAccount = currentUserId != null && currentUserId.isNotEmpty && lastUserId != null && lastUserId.isNotEmpty && currentUserId != lastUserId;
    final switchedHousehold = currentHouseholdId != null && currentHouseholdId.isNotEmpty && lastHouseholdId != null && lastHouseholdId.isNotEmpty && currentHouseholdId != lastHouseholdId;
    final noRecordedContext = (lastUserId == null || lastUserId.isEmpty) && (lastHouseholdId == null || lastHouseholdId.isEmpty);
    final hasLocalData = _entries.isNotEmpty || _members.isNotEmpty || _budgets.isNotEmpty || _recurringRules.isNotEmpty || _billReminders.isNotEmpty;

    if (cloud != null && cloud.canSync) {
      if (switchedAccount || switchedHousehold || (noRecordedContext && hasLocalData && currentUserId != null && currentUserId.isNotEmpty)) {
        await clearLocalHouseholdData(resetDeviceSettings: true);
      }
      await refreshFromCloud();
      await ensureMemberForUser(email: email ?? cloud.email);
      await _recordSignedInContext();
      await refreshQuickSetupState(isNewUser: false);
      notifyListeners();
      return;
    }

    final address = email?.trim();
    final normalized = address?.toLowerCase();
    final belongsToUser =
        normalized != null &&
        _members.any((m) => m.email?.trim().toLowerCase() == normalized);

    if (_members.isNotEmpty && !belongsToUser) {
      await clearLocalHouseholdData(resetDeviceSettings: true);
    }

    await ensureMemberForUser(email: address);
    await _recordSignedInContext();
    await refreshQuickSetupState(isNewUser: false);
    notifyListeners();
  }

  Future<void> signOut() async {
    final cloud = this.cloud;
    _suppressRemoteRefresh = true;
    try {
      await clearLocalHouseholdData(resetDeviceSettings: true);
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_lastSignedInUserIdKey);
      await prefs.remove(_lastHouseholdIdKey);
      if (cloud != null) {
        await cloud.signOut();
      }
    } finally {
      _suppressRemoteRefresh = false;
    }
  }

  /// Ensures the signed-in user has a Person/member profile in the local ledger.
  Future<void> ensureMemberForUser({String? email}) async {
    final address = (email ?? cloud?.email)?.trim();
    if (address == null || address.isEmpty) return;
    final normalized = address.toLowerCase();
    final existing = _members
        .where((m) => m.email?.trim().toLowerCase() == normalized)
        .toList();
    if (existing.isNotEmpty) return;
    await addMember(
      name: address.split('@').first,
      colorValue: AppColors
          .memberPalette[_members.length % AppColors.memberPalette.length]
          .toARGB32(),
      openingDate: _month.start,
      email: address,
    );
  }

  /// Uploads this device's full ledger to the connected household. Used right
  /// after creating a household so the second phone receives the real data.
  Future<void> uploadLedgerToCloud() async {
    final cloud = this.cloud;
    if (cloud == null || !cloud.canSync) return;
    _suppressRemoteRefresh = true;
    try {
      await ensureMemberForUser(email: cloud.email);
      if (cloud.email != null && _members.isNotEmpty) {
        final normalized = cloud.email!.trim().toLowerCase();
        final idx = _members.indexWhere(
          (m) => m.email?.trim().toLowerCase() == normalized,
        );
        if (idx == -1) {
          // attach email to first member without email as fallback
          final firstNoEmail = _members.indexWhere(
            (m) => m.email == null || m.email!.trim().isEmpty,
          );
          if (firstNoEmail != -1) {
            _members = [..._members];
            _members[firstNoEmail] = _members[firstNoEmail].copyWith(
              email: cloud.email,
            );
            await _repository.upsertMember(_members[firstNoEmail]);
          }
        }
      }
      await cloud.replaceLedger(members: _members, entries: _entries);
    } catch (error) {
      _error = error.toString();
    } finally {
      _suppressRemoteRefresh = false;
    }
  }

  /// Pulls the household ledger, replaying any offline writes first. An empty
  /// household adopts this device's data instead of wiping it.
  Future<void> clearLocalHouseholdData({bool resetDeviceSettings = false}) async {
    await _repository.clearAll();
    final prefs = await SharedPreferences.getInstance();
    // Clear categories + pending sync markers.
    await CategoryStore().clearAll();
    // Clear budget alert dedupe keys.
    for (final key in prefs.getKeys().where((k) => k.startsWith('budget_alert:')).toList()) {
      await prefs.remove(key);
    }
    // Clear savings goals (local-only).
    await prefs.remove('savings_goals_v1');
    if (resetDeviceSettings) {
      await prefs.remove(_currencyKey);
      // Keep theme? it's a device preference; leave it.
      _currencyCode = 'CAD';
      CurrencyConfig.setCode(_currencyCode);
    }
    _categoryService.clear();
    _members = const [];
    _entries = const [];
    _budgets = const [];
    _recurringRules = const [];
    _billReminders = const [];
    _goals = const [];
    _memberFilter = null;
    notifyListeners();
  }

  String _onboardingKeyFor(CloudSync? cloud) {
    final userKey = cloud?.userId ?? cloud?.email?.toLowerCase() ?? 'local';
    return 'onboarding_done_$userKey';
  }

  String _profileKey(String field, CloudSync? cloud) {
    final userKey = cloud?.userId ?? cloud?.email?.toLowerCase() ?? 'local';
    return 'profile_${field}_$userKey';
  }

  Future<void> loadUserProfile() async {
    final cloud = this.cloud;
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString(_profileKey('name', cloud))?.trim();
    final phone = prefs.getString(_profileKey('phone', cloud))?.trim();
    final photo = prefs.getString(_profileKey('photo', cloud))?.trim();
    final photoStorage = prefs.getString(_profileKey('photo_storage', cloud))?.trim();
    _profileName = (name == null || name.isEmpty) ? null : name;
    _profilePhone = (phone == null || phone.isEmpty) ? null : phone;
    _profilePhotoPath = (photo == null || photo.isEmpty) ? null : photo;
    _profilePhotoStoragePath = (photoStorage == null || photoStorage.isEmpty) ? null : photoStorage;

    if (cloud != null && cloud.canSync) {
      try {
        final remote = await cloud.fetchMyProfile();
        if (remote != null) {
          final remoteName = remote.displayName?.trim();
          final remotePhone = remote.phone?.trim();
          final remotePhotoStorage = remote.photoStoragePath?.trim();
          if (remoteName != null && remoteName.isNotEmpty) _profileName = remoteName;
          if (remotePhone != null && remotePhone.isNotEmpty) _profilePhone = remotePhone;
          if (remotePhotoStorage != null && remotePhotoStorage.isNotEmpty) {
            _profilePhotoStoragePath = remotePhotoStorage;
            if (_profilePhotoPath == null || _profilePhotoPath!.isEmpty || !File(_profilePhotoPath!).existsSync()) {
              final downloaded = await cloud.downloadProfilePhoto(remotePhotoStorage);
              if (downloaded != null && downloaded.isNotEmpty) {
                _profilePhotoPath = downloaded;
              }
            }
          }
          await _persistProfileLocally(cloud);
        }
      } catch (_) {}
    }
  }

  Future<void> _persistProfileLocally(CloudSync? cloud) async {
    final prefs = await SharedPreferences.getInstance();
    Future<void> setOrRemove(String field, String? value) async {
      final key = _profileKey(field, cloud);
      if (value == null || value.trim().isEmpty) {
        await prefs.remove(key);
      } else {
        await prefs.setString(key, value.trim());
      }
    }
    await setOrRemove('name', _profileName);
    await setOrRemove('phone', _profilePhone);
    await setOrRemove('photo', _profilePhotoPath);
    await setOrRemove('photo_storage', _profilePhotoStoragePath);
  }

  Future<void> saveUserProfile({
    String? displayName,
    String? phone,
    String? photoPath,
    bool clearPhoto = false,
  }) async {
    final cloud = this.cloud;
    final cleanName = displayName?.trim();
    final cleanPhone = phone?.trim();
    final cleanPhoto = clearPhoto ? null : photoPath?.trim();

    _profileName = (cleanName == null || cleanName.isEmpty) ? null : cleanName;
    _profilePhone = (cleanPhone == null || cleanPhone.isEmpty) ? null : cleanPhone;
    if (clearPhoto) {
      _profilePhotoPath = null;
      _profilePhotoStoragePath = null;
    } else if (cleanPhoto != null && cleanPhoto.isNotEmpty) {
      _profilePhotoPath = cleanPhoto;
      // if a new local file is selected, clear old storage path so we upload
      if (!cleanPhoto.startsWith('http')) {
        _profilePhotoStoragePath = null;
      }
    }

    // 1. Always persist locally and update UI immediately so changes never feel stuck.
    await _persistProfileLocally(cloud);
    notifyListeners();

    // 2. Keep the signed-in user's ledger Member name in sync with their display name.
    if (_profileName != null && cloud?.email != null) {
      final normalized = cloud!.email!.trim().toLowerCase();
      final match = _members
          .where((m) => m.email?.trim().toLowerCase() == normalized)
          .firstOrNull;
      if (match != null && match.name != _profileName) {
        await saveMember(match.copyWith(name: _profileName));
      }
    }

    // 3. Upload photo independently so a Storage error never blocks saving name/phone.
    Object? photoError;
    if (cloud != null &&
        cloud.canSync &&
        _profilePhotoPath != null &&
        _profilePhotoPath!.isNotEmpty &&
        _profilePhotoStoragePath == null) {
      try {
        final uploaded = await cloud.uploadProfilePhoto(_profilePhotoPath!);
        if (uploaded != null && uploaded.isNotEmpty) {
          _profilePhotoStoragePath = uploaded;
          await _persistProfileLocally(cloud);
        }
      } catch (e) {
        photoError = e;
      }
    }

    // 4. Always upsert display_name / phone (and photo path if uploaded).
    if (cloud != null && cloud.canSync) {
      await cloud.upsertMyProfile(
        displayName: _profileName,
        phone: _profilePhone,
        photoStoragePath: _profilePhotoStoragePath,
      );
    }

    notifyListeners();

    if (photoError != null) {
      throw Exception('Profile text saved, but photo upload failed: $photoError');
    }
  }

  Future<void> _applyHouseholdCurrency() async {
    final cloud = this.cloud;
    final code = cloud?.household?.currencyCode;
    if (code == null || code.isEmpty) {
      // Migrate existing local currency to household when missing.
      if (cloud != null && cloud.canSync) {
        try {
          await cloud.updateHouseholdCurrency(_currencyCode);
        } catch (_) {}
      }
      return;
    }
    if (_currencyCode == code) {
      CurrencyConfig.setCode(code);
      return;
    }
    _currencyCode = code;
    CurrencyConfig.setCode(code);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_currencyKey, code);
  }

  Future<void> refreshQuickSetupState({bool? isNewUser}) async {
    final cloud = this.cloud;
    if (cloud == null || !cloud.isSignedIn) {
      _needsQuickSetup = false;
      _quickSetupIsNewUser = false;
      _profileName = null;
      _profilePhone = null;
      _profilePhotoPath = null;
      return;
    }
    await loadUserProfile();
    final prefs = await SharedPreferences.getInstance();
    final done = prefs.getBool(_onboardingKeyFor(cloud)) ?? false;
    _needsQuickSetup = !done;
    if (isNewUser != null) _quickSetupIsNewUser = isNewUser;
  }

  Future<void> completeQuickSetup({
    required String currencyCode,
    required bool enableAppLock,
    String? displayName,
    String? phone,
    String? photoPath,
    bool skipped = false,
  }) async {
    final cloud = this.cloud;
    final prefs = await SharedPreferences.getInstance();
    if (!skipped) {
      await setCurrencyCode(currencyCode);
      final appLock = AppLockService();
      await appLock.setEnabled(enableAppLock);
      await saveUserProfile(
        displayName: displayName,
        phone: phone,
        photoPath: photoPath,
      );
    }
    if (cloud != null && cloud.isSignedIn) {
      await prefs.setBool(_onboardingKeyFor(cloud), true);
    }
    _needsQuickSetup = false;
    notifyListeners();
  }

  Future<void> _recordSignedInContext() async {
    final cloud = this.cloud;
    final userId = cloud?.userId;
    final householdId = cloud?.household?.id;
    final prefs = await SharedPreferences.getInstance();
    if (userId == null || userId.isEmpty) {
      await prefs.remove(_lastSignedInUserIdKey);
    } else {
      await prefs.setString(_lastSignedInUserIdKey, userId);
    }
    if (householdId == null || householdId.isEmpty) {
      await prefs.remove(_lastHouseholdIdKey);
    } else {
      await prefs.setString(_lastHouseholdIdKey, householdId);
    }
  }

  // ---- Backup / restore ----

  Future<CsvImportResult> importCsvFromText(String raw, {required String memberId}) async {
    final member = memberById(memberId);
    if (member == null) {
      throw StateError('Selected member not found.');
    }
    final result = const CsvImportService().importFromText(text: raw, member: member, existing: _entries);
    for (final entry in result.imported) {
      await saveEntry(entry);
    }
    return result;
  }

  Future<String> exportBackupJson() async {
    final db = await AppDatabase.instance();
    final reminderRows = await db.query('bill_reminders');
    final payload = <String, Object?>{
      'members': _members.map((m) => m.toMap()).toList(),
      'entries': _entries.map((e) => e.toMap()).toList(),
      'budgets': (await _budgetService.loadIncludingDeleted())
          .map((b) => b.toMap())
          .toList(),
      'recurringRules': (await _recurringService.loadIncludingDeleted())
          .map((r) => r.toMap())
          .toList(),
      'billReminders': reminderRows,
      'customCategories': {
        'expense': _categoryService.customExpenseCategories,
        'income': _categoryService.customIncomeCategories,
        'cardPayment': _categoryService.customCardPaymentCategories,
      },
    };
    return const BackupService().exportJson(payload);
  }

  Future<void> importBackupJson(String raw) async {
    final map = const BackupService().decodeJson(raw);
    final members = ((map['members'] as List?) ?? const [])
        .whereType<Map<dynamic, dynamic>>()
        .map((e) => Map<String, Object?>.from(e))
        .map((m) => Member.fromMap(m))
        .toList();
    final entries = ((map['entries'] as List?) ?? const [])
        .whereType<Map<dynamic, dynamic>>()
        .map((e) => Map<String, Object?>.from(e))
        .map((e) => LedgerEntry.fromMap(e))
        .toList();
    final budgets = ((map['budgets'] as List?) ?? const [])
        .whereType<Map<dynamic, dynamic>>()
        .map((e) => Map<String, Object?>.from(e))
        .map((b) => Budget.fromMap(b))
        .toList();
    final recurringRules = ((map['recurringRules'] as List?) ?? const [])
        .whereType<Map<dynamic, dynamic>>()
        .map((e) => Map<String, Object?>.from(e))
        .map((r) => RecurringRule.fromMap(r))
        .toList();
    final reminders = ((map['billReminders'] as List?) ?? const [])
        .whereType<Map<dynamic, dynamic>>()
        .map((e) => Map<String, Object?>.from(e))
        .map((r) => BillReminder.fromMap(r))
        .toList();

    await _repository.clearAll();
    for (final m in members) {
      await _repository.upsertMember(m);
    }
    for (final e in entries) {
      await _repository.upsertEntry(e);
    }

    final db = await AppDatabase.instance();
    await db.delete('budgets');
    for (final b in budgets) {
      await db.insert('budgets', b.toMap());
    }
    await db.delete('recurring_rules');
    for (final r in recurringRules) {
      await db.insert('recurring_rules', r.toMap());
    }
    await db.delete('bill_reminders');
    for (final r in reminders) {
      await db.insert('bill_reminders', r.toMap());
    }

    final cats = map['customCategories'];
    if (cats is Map<dynamic, dynamic>) {
      final catsMap = Map<String, Object?>.from(cats);
      final expense =
          (catsMap['expense'] as List?)?.whereType<String>().toList() ??
          const <String>[];
      final income =
          (catsMap['income'] as List?)?.whereType<String>().toList() ??
          const <String>[];
      final card =
          (catsMap['cardPayment'] as List?)?.whereType<String>().toList() ??
          const <String>[];
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('custom_expense_categories', expense);
      await prefs.setStringList('custom_income_categories', income);
      await prefs.setStringList('custom_card_payment_categories', card);
      await _categoryService.load();
    }

    _members = await _repository.loadMembers();
    _entries = await _repository.loadEntries();
    _budgets = await _budgetService.load();
    _recurringRules = await _recurringService.load();
    _goals = await _goalService.load();
    await loadBillReminders();
    notifyListeners();
  }

  Future<void> _syncHomeWidget() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      int bank = 0;
      int card = 0;
      for (final e in _entries) {
        if (e.type == EntryType.cardPayment) continue;
        final delta = e.type == EntryType.income ? e.amountCents : -e.amountCents;
        if (e.account == LedgerAccount.card) {
          card += delta;
        } else {
          bank += delta;
        }
      }
      await prefs.setString('widget_balance', 'Bank ${formatMoneyPlain(bank)} | Card ${formatMoneyPlain(card)}');
      await prefs.setString('widget_month', _month.label);
    } catch (_) {}
  }

  Completer<void>? _cloudRefreshCompleter;

  Future<void> refreshFromCloud() async {
    if (_cloudRefreshing) {
      _cloudRefreshQueued = true;
      await _cloudRefreshCompleter?.future;
      return;
    }
    _cloudRefreshing = true;
    _cloudRefreshCompleter = Completer<void>();
    try {
      do {
        _cloudRefreshQueued = false;
        await _refreshFromCloudImpl();
      } while (_cloudRefreshQueued);
      _cloudRefreshCompleter?.complete();
    } catch (e, st) {
      if (!(_cloudRefreshCompleter?.isCompleted ?? true)) {
        _cloudRefreshCompleter?.completeError(e, st);
      }
      rethrow;
    } finally {
      _cloudRefreshing = false;
      _cloudRefreshCompleter = null;
    }
  }

  Future<void> _refreshFromCloudImpl() async {
    final cloud = this.cloud;
    if (cloud == null || !cloud.canSync) return;

    await cloud.flush();
    final remote = await cloud.downloadLedger();
    if (remote == null) return;

    if (remote.members.isEmpty) {
      if (_members.isNotEmpty) {
        await cloud.replaceLedger(members: _members, entries: _entries);
      }
      await _syncCategoriesFromCloud();
      await _syncBudgetsFromCloud();
      await _syncRecurringRulesFromCloud();
      await _applyHouseholdCurrency();
      try { await loadUserProfile(); } catch (_) {}
      await _syncHomeWidget();
      notifyListeners();
      return;
    }

    // Preserve local members not yet in remote (pending push failed).
    final remoteIds = {for (final m in remote.members) m.id};
    final localOnlyMembers = _members
        .where((m) => !remoteIds.contains(m.id))
        .toList();
    final mergedMembers = [...remote.members, ...localOnlyMembers];

    // Preserve local entries for members not yet in remote.
    final localById = {for (final e in _entries) e.id: e};
    final mergedRemote = <LedgerEntry>[];
    for (final re in remote.entries) {
      final local = localById[re.id];
      var merged = re;
      if (local != null) {
        if ((merged.receiptPath == null || merged.receiptPath!.isEmpty) &&
            local.receiptPath != null && local.receiptPath!.isNotEmpty) {
          merged = merged.copyWith(receiptPath: local.receiptPath);
        }
        if ((merged.receiptStoragePath == null || merged.receiptStoragePath!.isEmpty) &&
            local.receiptStoragePath != null && local.receiptStoragePath!.isNotEmpty) {
          merged = merged.copyWith(receiptStoragePath: local.receiptStoragePath);
        }
      }
      if ((merged.receiptPath == null || merged.receiptPath!.isEmpty) &&
          merged.receiptStoragePath != null && merged.receiptStoragePath!.isNotEmpty) {
        final localPath = await cloud.downloadReceipt(merged.receiptStoragePath!);
        if (localPath != null) {
          merged = merged.copyWith(receiptPath: localPath);
        }
      }
      mergedRemote.add(merged);
    }
    final remoteEntryIds = {for (final e in mergedRemote) e.id};
    final localOnlyEntries = _entries
        .where((e) => !remoteEntryIds.contains(e.id))
        .toList();
    final mergedEntries = [...mergedRemote, ...localOnlyEntries];

    await _repository.replaceEverything(
      members: mergedMembers,
      entries: mergedEntries,
    );
    _members = await _repository.loadMembers();
    _entries = await _repository.loadEntries();
    if (_memberFilter != null && memberById(_memberFilter) == null) {
      _memberFilter = null;
    }
    await _syncCategoriesFromCloud();
    await _syncBudgetsFromCloud();
    await _applyHouseholdCurrency();
    try { await loadUserProfile(); } catch (_) {}
    await _syncHomeWidget();
    notifyListeners();
  }

  Future<void> _refreshFromCloudDebounced() async {
    if (_suppressRemoteRefresh) return;
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (_suppressRemoteRefresh) return;
    await refreshFromCloud();
  }

  // ---- Budgets ----

  Future<void> loadBudgets() async {
    try {
      _budgets = await _budgetService.load();
    } catch (_) {
      _budgets = const [];
    }
  }

  Future<void> saveBudget(Budget budget) async {
    await _budgetService.save(budget);
    await loadBudgets();
    notifyListeners();
    await cloud?.pushBudget(_toHouseholdBudget(budget));
    await _checkBudgetAlerts();
  }

  Future<void> deleteBudget(String id) async {
    await _budgetService.delete(id);
    await loadBudgets();
    notifyListeners();
    await cloud?.deleteBudgetRemote(id);
  }

  Future<void> _syncBudgetsFromCloud() async {
    final c = cloud;
    if (c == null || !c.canSync) return;
    final remote = await c.downloadBudgets();
    final local = await _budgetService.load();
    final localById = {for (final b in local) b.id: b};
    final remoteById = {for (final b in remote) b.id: b};

    // Push local-only budgets.
    for (final b in local) {
      if (!remoteById.containsKey(b.id)) {
        await c.pushBudget(_toHouseholdBudget(b));
      }
    }

    // Merge remote into local (newer updatedAt wins).
    for (final rb in remote) {
      final localBudget = localById[rb.id];
      final mapped = _fromHouseholdBudget(rb);
      if (localBudget == null || rb.updatedAt.isAfter(localBudget.updatedAt)) {
        await _budgetService.save(mapped);
      }
    }

    // If local is newer than remote, push it.
    for (final b in local) {
      final rb = remoteById[b.id];
      if (rb != null && b.updatedAt.isAfter(rb.updatedAt)) {
        await c.pushBudget(_toHouseholdBudget(b));
      }
    }

    await loadBudgets();
  }

  HouseholdBudget _toHouseholdBudget(Budget b) => HouseholdBudget(
    id: b.id,
    memberId: b.memberId,
    category: b.category,
    monthlyLimitCents: b.monthlyLimitCents,
    isActive: b.isActive,
    updatedAt: b.updatedAt.toUtc(),
  );

  Budget _fromHouseholdBudget(HouseholdBudget b) => Budget(
    id: b.id,
    memberId: b.memberId,
    category: b.category,
    monthlyLimitCents: b.monthlyLimitCents,
    isActive: b.isActive,
    updatedAt: b.updatedAt.toLocal(),
  );

  List<BudgetStatus> get budgetStatuses => _budgetService.statuses(
    budgets: _budgets,
    entries: _entries,
    month: _month,
  );

  String weeklyDigestBody() {
    final now = DateTime.now();
    final startOfThisWeek = DateTime(now.year, now.month, now.day).subtract(Duration(days: now.weekday - DateTime.monday));
    final startOfLastWeek = startOfThisWeek.subtract(const Duration(days: 7));
    int spentThis = 0;
    int spentLast = 0;
    for (final e in _entries) {
      if (e.type != EntryType.expense) continue;
      final d = DateTime(e.date.year, e.date.month, e.date.day);
      if (!d.isBefore(startOfThisWeek) && d.isBefore(startOfThisWeek.add(const Duration(days: 7)))) {
        spentThis += e.amountCents;
      } else if (!d.isBefore(startOfLastWeek) && d.isBefore(startOfThisWeek)) {
        spentLast += e.amountCents;
      }
    }
    if (spentLast == 0) {
      return 'You spent ${formatMoneyPlain(spentThis)} this week. Tap to see your summary.';
    }
    final diff = spentThis - spentLast;
    if (diff > 0) return 'You spent ${formatMoneyPlain(spentThis)} this week, up ${formatMoneyPlain(diff)} vs last week.';
    if (diff < 0) return 'You spent ${formatMoneyPlain(spentThis)} this week, down ${formatMoneyPlain(diff.abs())} vs last week.';
    return 'You spent ${formatMoneyPlain(spentThis)} this week, same as last week.';
  }

  Future<void> loadGoals() async {
    _goals = await _goalService.load();
  }

  Future<void> saveGoal(SavingsGoal goal) async {
    await _goalService.save(goal);
    await loadGoals();
    notifyListeners();
  }

  Future<void> deleteGoal(String id) async {
    await _goalService.delete(id);
    await loadGoals();
    notifyListeners();
  }

  Future<void> addGoalSavedAmount(String id, int deltaCents) async {
    final goal = _goals.where((g) => g.id == id).firstOrNull;
    if (goal == null) return;
    final next = (goal.savedCents + deltaCents).clamp(0, 1 << 30);
    await saveGoal(goal.copyWith(savedCents: next, updatedAt: DateTime.now().toUtc()));
  }

  Future<void> _checkBudgetAlerts() async {
    try {
      final alerts = await _budgetService.newlyCrossedAlerts(
        budgets: _budgets,
        entries: _entries,
        month: _month,
      );
      for (var i = 0; i < alerts.length; i++) {
        final a = alerts[i];
        final label = a.threshold == 100 ? 'Budget reached' : 'Budget at 80%';
        await NotificationService.instance.showBudgetAlert(
          id: 800000 + i,
          title: '$label: ${a.budget.category}',
          body:
              'Spent ${formatMoneyPlain(a.spentCents)} of ${formatMoneyPlain(a.budget.monthlyLimitCents)} this month.',
          payload: 'budget:${a.budget.category}',
        );
      }
    } catch (_) {}
  }

  // ---- Recurring transactions ----

  Future<void> loadRecurringRules() async {
    try {
      _recurringRules = await _recurringService.load();
    } catch (_) {
      _recurringRules = const [];
    }
  }

  Future<void> saveRecurringRule(RecurringRule rule) async {
    await _recurringService.save(rule);
    await loadRecurringRules();
    notifyListeners();
    await cloud?.pushRecurringRule(_toHouseholdRecurringRule(rule));
    await materializeDueRecurring();
  }

  Future<void> deleteRecurringRule(String id) async {
    final existing = _recurringRules.where((r) => r.id == id).firstOrNull;
    await _recurringService.delete(id);
    await loadRecurringRules();
    notifyListeners();
    final now = DateTime.now();
    final tombstone =
        (existing ??
                RecurringRule(
                  id: id,
                  memberId: '',
                  particulars: '',
                  type: EntryType.expense,
                  account: LedgerAccount.bank,
                  amountCents: 0,
                  frequency: RecurringFrequency.monthly,
                  dayOfMonth: 1,
                  nextRunDate: now,
                  updatedAt: now,
                ))
            .copyWith(deletedAt: now, updatedAt: now, isActive: false);
    await cloud?.pushRecurringRule(_toHouseholdRecurringRule(tombstone));
  }

  Future<int> materializeDueRecurring({DateTime? now}) async {
    if (_recurringRules.isEmpty) return 0;
    final existingIds = _entries.map((e) => e.id).toSet();
    final result = _recurringService.materializeDue(
      rules: _recurringRules,
      now: now ?? DateTime.now(),
      existingEntryIds: existingIds,
    );
    if (result.entries.isEmpty && result.updatedRules.isEmpty) return 0;

    for (final entry in result.entries) {
      await _repository.upsertEntry(entry);
      final cloud = this.cloud;
      if (cloud != null && cloud.canSync) {
        await cloud.pushEntry(entry);
      }
    }
    for (final rule in result.updatedRules) {
      await _recurringService.save(rule);
      await cloud?.pushRecurringRule(_toHouseholdRecurringRule(rule));
    }

    if (result.entries.isNotEmpty) {
      _entries = await _repository.loadEntries();
    }
    await loadRecurringRules();
    notifyListeners();
    if (result.entries.isNotEmpty) {
      await _checkBudgetAlerts();
    }
    return result.entries.length;
  }

  Future<void> _syncRecurringRulesFromCloud() async {
    final c = cloud;
    if (c == null || !c.canSync) return;
    final remote = await c.downloadRecurringRules();
    final local = await _recurringService.loadIncludingDeleted();
    final localById = {for (final r in local) r.id: r};
    final remoteById = {for (final r in remote) r.id: r};

    // Push local-only recurring rules/tombstones.
    for (final r in local) {
      if (!remoteById.containsKey(r.id)) {
        await c.pushRecurringRule(_toHouseholdRecurringRule(r));
      }
    }

    // Merge remote rules by updatedAt (tombstones propagate).
    for (final rr in remote) {
      final localRule = localById[rr.id];
      final mapped = _fromHouseholdRecurringRule(rr);
      if (localRule == null || rr.updatedAt.isAfter(localRule.updatedAt)) {
        await _recurringService.save(mapped);
      } else if (localRule.updatedAt.isAfter(rr.updatedAt)) {
        await c.pushRecurringRule(_toHouseholdRecurringRule(localRule));
      }
    }

    await loadRecurringRules();
    notifyListeners();
  }

  HouseholdRecurringRule _toHouseholdRecurringRule(RecurringRule r) =>
      HouseholdRecurringRule(
        id: r.id,
        memberId: r.memberId,
        paidByMemberId: r.paidByMemberId,
        particulars: r.particulars,
        type: r.type.name,
        account: r.account.name,
        amountCents: r.amountCents,
        category: r.category,
        note: r.note,
        frequency: r.frequency.name,
        dayOfMonth: r.dayOfMonth,
        nextRunDate: r.nextRunDate,
        lastGeneratedDate: r.lastGeneratedDate,
        isActive: r.isActive,
        updatedAt: r.updatedAt.toUtc(),
        deletedAt: r.deletedAt?.toUtc(),
      );

  RecurringRule _fromHouseholdRecurringRule(HouseholdRecurringRule r) =>
      RecurringRule(
        id: r.id,
        memberId: r.memberId,
        paidByMemberId: r.paidByMemberId,
        particulars: r.particulars,
        type: EntryType.fromStorage(r.type),
        account: LedgerAccount.fromStorage(r.account),
        amountCents: r.amountCents,
        category: r.category,
        note: r.note,
        frequency: RecurringFrequency.fromStorage(r.frequency),
        dayOfMonth: r.dayOfMonth,
        nextRunDate: r.nextRunDate,
        lastGeneratedDate: r.lastGeneratedDate,
        isActive: r.isActive,
        updatedAt: r.updatedAt.toLocal(),
        deletedAt: r.deletedAt?.toLocal(),
      );

  // ---- Custom categories (delegated to CategoryService) ----

  Future<bool> addCustomCategory(
    String name, {
    required bool income,
    required bool cardPayment,
  }) async {
    final ok = await _categoryService.add(
      name,
      income: income,
      cardPayment: cardPayment,
      cloud: cloud,
    );
    if (ok) notifyListeners();
    return ok;
  }

  Future<void> removeCustomCategory(
    String name, {
    required bool income,
    required bool cardPayment,
  }) async {
    await _categoryService.remove(
      name,
      income: income,
      cardPayment: cardPayment,
      cloud: cloud,
    );
    notifyListeners();
  }

  Future<void> _syncCategoriesFromCloud() async {
    await _categoryService.syncFromCloud(cloud);
    notifyListeners();
  }
}
