import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/ledger_entry.dart';
import '../models/member.dart';
import '../utils/dates.dart';
import 'cloud_backend.dart';
import 'cloud_config.dart';
import 'cloud_models.dart';

/// Talks to a Supabase project. Auth is email OTP: the app asks Supabase to
/// mail a six-digit code, then exchanges it for a session. No redirect URL or
/// deep-link configuration is needed.
class SupabaseBackend implements CloudBackend {
  SupabaseBackend._(this._client, this._url);

  final SupabaseClient _client;
  final String _url;

  static SupabaseClient? _sharedClient;
  static String? _sharedUrl;
  static String? _sharedKey;

  static Future<CloudBackend> create(CloudConfig config) async {
    final url = config.normalizedUrl;
    final key = config.key.trim();

    if (_sharedClient == null || _sharedUrl != url || _sharedKey != key) {
      if (_sharedClient != null) {
        await Supabase.instance.dispose();
        _sharedClient = null;
      }
      final instance = await Supabase.initialize(
        url: url,
        publishableKey: key,
        debug: false,
      );
      _sharedClient = instance.client;
      _sharedUrl = url;
      _sharedKey = key;
    }

    final backend = SupabaseBackend._(_sharedClient!, url);
    await backend.initialize();
    return backend;
  }

  SupabaseClient get _db => _client;

  @override
  Future<void> initialize() async {
    if (_client.auth.currentSession != null) return;

    // Supabase restores the stored session asynchronously. Only wait when a
    // saved token exists, so a first launch opens instantly.
    final host = Uri.tryParse(_url)?.host ?? '';
    final project = host.isEmpty ? '' : host.split('.').first;
    final prefs = await SharedPreferences.getInstance();
    final hasToken =
        project.isNotEmpty && prefs.containsKey('sb-$project-auth-token');
    if (!hasToken) return;

    try {
      await _client.auth.onAuthStateChange
          .firstWhere((state) => state.event == AuthChangeEvent.initialSession)
          .timeout(const Duration(seconds: 6));
    } catch (_) {
      // No usable session; the user can sign in again.
    }
  }

  @override
  CloudSession? get session {
    final user = _client.auth.currentUser;
    if (user == null) return null;
    return CloudSession(userId: user.id, email: user.email ?? '');
  }

  @override
  Future<CloudSession> signUp(String email, String password) async {
    final response = await _client.auth.signUp(
      email: email.trim(),
      password: password,
    );
    final user = response.user;
    if (user == null) {
      throw Exception('Could not create the account.');
    }
    if (response.session == null) {
      // Email confirmation is still on in the project. Confirm the account
      // directly so the user can sign in without clicking an email link
      // (which expires quickly and redirects to localhost).
      try {
        await _client.rpc('confirm_user', params: {'p_user_id': user.id});
      } catch (_) {
        throw Exception(
          'Account created, but email confirmation is required. Disable '
          '"Confirm email" in Supabase: Authentication -> Providers -> Email.',
        );
      }
    }
    // Sign in to obtain a session (confirm_user does not create one).
    final signedIn = await _client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
    final signedInUser = signedIn.user;
    if (signedInUser == null) {
      throw Exception('Account created but sign-in failed. Try signing in.');
    }
    return CloudSession(
      userId: signedInUser.id,
      email: signedInUser.email ?? email.trim(),
    );
  }

  @override
  Future<CloudSession> signInWithPassword(String email, String password) async {
    final response = await _client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
    final user = response.user;
    if (user == null) {
      throw Exception('Invalid email or password.');
    }
    return CloudSession(userId: user.id, email: user.email ?? email.trim());
  }

  @override
  Future<void> updatePassword(String newPassword) async {
    await _client.auth.updateUser(UserAttributes(password: newPassword));
  }

  @override
  Future<void> signOut() => _client.auth.signOut();

  @override
  Future<void> resetPasswordForEmail(String email) async {
    await _client.auth.resetPasswordForEmail(
      email.trim(),
      redirectTo: 'finbud://reset-password',
    );
  }

  @override
  Future<HouseholdInfo?> currentHousehold() async {
    final user = _client.auth.currentUser;
    if (user == null) return null;

    final rows = await _db
        .from('household_members')
        .select('household_id')
        .eq('user_id', user.id)
        .limit(1);
    if (rows.isEmpty) return null;

    final householdId = rows.first['household_id'] as String;
    return _householdById(householdId);
  }

  Future<HouseholdInfo?> _householdById(String householdId) async {
    Map<String, dynamic>? household;
    try {
      household = await _db
          .from('households')
          .select('id, name, owner_id, currency_code')
          .eq('id', householdId)
          .maybeSingle();
    } catch (_) {
      household = await _db
          .from('households')
          .select('id, name, owner_id')
          .eq('id', householdId)
          .maybeSingle();
    }
    if (household == null) return null;

    final people = await _db
        .from('household_members')
        .select('user_id, email, role')
        .eq('household_id', householdId)
        .order('joined_at');

    return HouseholdInfo(
      id: household['id'] as String,
      name: household['name'] as String,
      ownerId: household['owner_id'] as String,
      currencyCode: household['currency_code'] as String?,
      people: [
        for (final row in people)
          HouseholdPerson(
            userId: row['user_id'] as String,
            email: (row['email'] as String?) ?? '',
            role: (row['role'] as String?) ?? 'member',
          ),
      ],
    );
  }

  @override
  Future<List<HouseholdInvite>> pendingInvites() async {
    final rows = await _db.rpc('my_invites');
    if (rows is! List) return const [];
    return [
      for (final row in rows.cast<Map<String, dynamic>>())
        HouseholdInvite(
          id: row['invite_id'] as String,
          householdName: (row['household_name'] as String?) ?? 'Household',
          invitedByEmail: (row['invited_by_email'] as String?) ?? '',
          createdAt: DateTime.tryParse((row['created_at'] as String?) ?? '')
              ?.toLocal(),
        ),
    ];
  }

  @override
  Future<HouseholdInfo> createHousehold(String name) async {
    final id = await _db.rpc(
      'create_household',
      params: {'p_name': name.trim()},
    );
    final household = await _householdById(id as String);
    if (household == null) {
      throw Exception('The household was created but could not be loaded.');
    }
    return household;
  }

  @override
  Future<void> acceptInvite(String inviteId) async {
    await _db.rpc('accept_invite', params: {'p_invite_id': inviteId});
  }

  @override
  Future<void> declineInvite(String inviteId) async {
    await _db.rpc('decline_invite', params: {'p_invite_id': inviteId});
  }

  @override
  Future<void> updateHouseholdCurrency(String householdId, String currencyCode) async {
    await _db.from('households').update({'currency_code': currencyCode}).eq('id', householdId);
  }

  @override
  Future<void> leaveHousehold() async {
    await _db.rpc('leave_household');
  }

  @override
  Future<String> inviteByEmail(String email) async {
    final id = await _db.rpc('create_invite', params: {'p_email': email});
    return id as String;
  }

  @override
  Future<RemoteLedger> downloadLedger(String householdId) async {
    final memberRows = await _db
        .from('members')
        .select()
        .eq('household_id', householdId)
        .order('sort_order');
    final entryRows = await _db
        .from('entries')
        .select()
        .eq('household_id', householdId)
        .order('date', ascending: false);

    return RemoteLedger(
      members: [for (final row in memberRows) _memberFromRow(row)],
      entries: [for (final row in entryRows) _entryFromRow(row)],
    );
  }

  @override
  Future<void> replaceLedger(
    String householdId, {
    required List<Member> members,
    required List<LedgerEntry> entries,
  }) async {
    await _db.rpc(
      'replace_ledger',
      params: {
        'p_members': [for (final member in members) _memberJson(member)],
        'p_entries': [for (final entry in entries) _entryJson(entry)],
      },
    );
  }

  @override
  Future<void> upsertMember(String householdId, Member member) async {
    await _db.from('members').upsert({
      ..._memberJson(member),
      'household_id': householdId,
    }, onConflict: 'household_id,id');
  }

  @override
  Future<void> deleteMember(String householdId, String memberId) async {
    if (householdId.trim().isEmpty || memberId.trim().isEmpty) return;
    await _db
        .from('members')
        .delete()
        .eq('household_id', householdId)
        .eq('id', memberId);
  }

  @override
  Future<void> upsertEntry(String householdId, LedgerEntry entry) async {
    await _db.from('entries').upsert({
      ..._entryJson(entry),
      'household_id': householdId,
    }, onConflict: 'household_id,id');
  }

  @override
  Future<void> deleteEntry(String householdId, String entryId) async {
    if (householdId.trim().isEmpty || entryId.trim().isEmpty) return;
    await _db
        .from('entries')
        .delete()
        .eq('household_id', householdId)
        .eq('id', entryId);
  }

  @override
  Future<List<HouseholdCategory>> downloadCategories(String householdId) async {
    final rows = await _db
        .from('household_categories')
        .select()
        .eq('household_id', householdId)
        .order('created_at');
    return [
      for (final row in rows)
        HouseholdCategory(
          kind: row['kind'] as String,
          name: row['name'] as String,
        ),
    ];
  }

  @override
  Future<void> upsertCategory(
    String householdId,
    HouseholdCategory category,
  ) async {
    await _db.from('household_categories').upsert({
      'household_id': householdId,
      'kind': category.kind,
      'name': category.name.trim(),
      'created_by': _client.auth.currentUser?.id,
    }, onConflict: 'household_id,kind,name');
  }

  @override
  Future<void> deleteCategory(
    String householdId,
    HouseholdCategory category,
  ) async {
    if (householdId.trim().isEmpty || category.name.trim().isEmpty) return;
    await _db
        .from('household_categories')
        .delete()
        .eq('household_id', householdId)
        .eq('kind', category.kind)
        .eq('name', category.name.trim());
  }

  @override
  Future<List<HouseholdBudget>> downloadBudgets(String householdId) async {
    final rows = await _db
        .from('household_budgets')
        .select()
        .eq('household_id', householdId)
        .order('updated_at');
    return [
      for (final row in rows)
        HouseholdBudget(
          id: row['id'] as String,
          memberId: row['member_id'] as String?,
          category: row['category'] as String,
          monthlyLimitCents: (row['monthly_limit_cents'] as num).toInt(),
          isActive: (row['is_active'] as bool?) ?? true,
          updatedAt:
              DateTime.tryParse((row['updated_at'] as String?) ?? '')
                  ?.toUtc() ??
              DateTime.now().toUtc(),
          deletedAt: DateTime.tryParse((row['deleted_at'] as String?) ?? '')
              ?.toUtc(),
        ),
    ];
  }

  @override
  Future<void> upsertBudget(String householdId, HouseholdBudget budget) async {
    await _db.from('household_budgets').upsert({
      'household_id': householdId,
      'id': budget.id,
      'member_id': budget.memberId,
      'category': budget.category,
      'monthly_limit_cents': budget.monthlyLimitCents,
      'is_active': budget.isActive,
      'updated_at': budget.updatedAt.toUtc().toIso8601String(),
      'deleted_at': budget.deletedAt?.toUtc().toIso8601String(),
      'updated_by': _client.auth.currentUser?.id,
    });
  }

  @override
  Future<void> deleteBudget(String householdId, String budgetId) async {
    if (householdId.trim().isEmpty || budgetId.trim().isEmpty) return;
    await _db
        .from('household_budgets')
        .delete()
        .eq('household_id', householdId)
        .eq('id', budgetId);
  }

  @override
  Future<List<HouseholdRecurringRule>> downloadRecurringRules(
    String householdId,
  ) async {
    final rows = await _db
        .from('household_recurring_rules')
        .select()
        .eq('household_id', householdId)
        .order('next_run_date');
    return [
      for (final row in rows)
        HouseholdRecurringRule(
          id: row['id'] as String,
          memberId: row['member_id'] as String,
          paidByMemberId: row['paid_by_member_id'] as String?,
          particulars: row['particulars'] as String,
          type: (row['type'] as String?) ?? 'expense',
          account: (row['account'] as String?) ?? 'bank',
          amountCents: (row['amount_cents'] as num).toInt(),
          category: row['category'] as String?,
          note: row['note'] as String?,
          frequency: (row['frequency'] as String?) ?? 'monthly',
          dayOfMonth: ((row['day_of_month'] as num?)?.toInt() ?? 1).clamp(
            1,
            31,
          ),
          nextRunDate: parseDateKey(row['next_run_date'] as String),
          lastGeneratedDate: row['last_generated_date'] == null
              ? null
              : parseDateKey(row['last_generated_date'] as String),
          isActive: (row['is_active'] as bool?) ?? true,
          updatedAt:
              DateTime.tryParse((row['updated_at'] as String?) ?? '')
                  ?.toUtc() ??
              DateTime.now().toUtc(),
          deletedAt: DateTime.tryParse((row['deleted_at'] as String?) ?? '')
              ?.toUtc(),
        ),
    ];
  }

  @override
  Future<void> upsertRecurringRule(
    String householdId,
    HouseholdRecurringRule rule,
  ) async {
    await _db.from('household_recurring_rules').upsert({
      'household_id': householdId,
      'id': rule.id,
      'member_id': rule.memberId,
      'paid_by_member_id': rule.paidByMemberId,
      'particulars': rule.particulars,
      'type': rule.type,
      'account': rule.account,
      'amount_cents': rule.amountCents,
      'category': rule.category,
      'note': rule.note,
      'frequency': rule.frequency,
      'day_of_month': rule.dayOfMonth,
      'next_run_date': formatDateKey(rule.nextRunDate),
      'last_generated_date': rule.lastGeneratedDate == null
          ? null
          : formatDateKey(rule.lastGeneratedDate!),
      'is_active': rule.isActive,
      'updated_at': rule.updatedAt.toUtc().toIso8601String(),
      'deleted_at': rule.deletedAt?.toUtc().toIso8601String(),
      'updated_by': _client.auth.currentUser?.id,
    });
  }

  @override
  Future<void> deleteRecurringRule(String householdId, String ruleId) async {
    if (householdId.trim().isEmpty || ruleId.trim().isEmpty) return;
    await _db
        .from('household_recurring_rules')
        .delete()
        .eq('household_id', householdId)
        .eq('id', ruleId);
  }

  @override
  Future<String?> uploadReceipt({
    required String householdId,
    required String entryId,
    required String localPath,
  }) async {
    final file = File(localPath);
    if (!await file.exists()) return null;
    final ext = localPath.contains('.') ? localPath.split('.').last : 'jpg';
    final objectPath = '$householdId/$entryId.$ext';
    await _client.storage.from('receipts').upload(
          objectPath,
          file,
          fileOptions: const FileOptions(upsert: true),
        );
    return objectPath;
  }

  @override
  Future<String?> downloadReceipt({
    required String householdId,
    required String storagePath,
  }) async {
    if (storagePath.trim().isEmpty) return null;
    final bytes = await _client.storage.from('receipts').download(storagePath);
    final dir = await getApplicationDocumentsDirectory();
    final receiptsDir = Directory(p.join(dir.path, 'receipts'));
    if (!await receiptsDir.exists()) await receiptsDir.create(recursive: true);
    final name = storagePath.replaceAll('/', '_');
    final file = File(p.join(receiptsDir.path, name));
    await file.writeAsBytes(bytes);
    return file.path;
  }

  @override
  Future<HouseholdProfile?> fetchMyProfile(String householdId, String userId) async {
    try {
      final row = await _db
          .from('household_members')
          .select('user_id, display_name, phone, photo_storage_path, updated_at')
          .eq('household_id', householdId)
          .eq('user_id', userId)
          .maybeSingle();
      if (row == null) return null;
      return HouseholdProfile(
        userId: row['user_id'] as String? ?? userId,
        displayName: (row['display_name'] as String?)?.trim(),
        phone: (row['phone'] as String?)?.trim(),
        photoStoragePath: (row['photo_storage_path'] as String?)?.trim(),
        updatedAt: DateTime.tryParse((row['updated_at'] as String?) ?? ''),
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> upsertMyProfile({
    required String householdId,
    required String userId,
    String? displayName,
    String? phone,
    String? photoStoragePath,
  }) async {
    await _db.from('household_members').update({
      'display_name': displayName,
      'phone': phone,
      'photo_storage_path': photoStoragePath,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('household_id', householdId).eq('user_id', userId);
  }

  @override
  Future<String?> uploadProfilePhoto({
    required String householdId,
    required String userId,
    required String localPath,
  }) async {
    final file = File(localPath);
    if (!await file.exists()) return null;
    final ext = localPath.contains('.') ? localPath.split('.').last : 'jpg';
    final objectPath = '$householdId/$userId.$ext';
    await _client.storage.from('profiles').upload(
          objectPath,
          file,
          fileOptions: const FileOptions(upsert: true),
        );
    return objectPath;
  }

  @override
  Future<String?> downloadProfilePhoto({
    required String householdId,
    required String storagePath,
  }) async {
    if (storagePath.trim().isEmpty) return null;
    final bytes = await _client.storage.from('profiles').download(storagePath);
    final dir = await getApplicationDocumentsDirectory();
    final profilesDir = Directory(p.join(dir.path, 'profiles'));
    if (!await profilesDir.exists()) await profilesDir.create(recursive: true);
    final name = storagePath.replaceAll('/', '_');
    final file = File(p.join(profilesDir.path, name));
    await file.writeAsBytes(bytes);
    return file.path;
  }

  @override
  CloudRealtimeSubscription subscribeToHousehold(
    String householdId,
    void Function() onChange,
  ) {
    final channel = _client.channel('household:$householdId');
    void handle(_) => onChange();

    channel.onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: 'entries',
      filter: PostgresChangeFilter(
        type: PostgresChangeFilterType.eq,
        column: 'household_id',
        value: householdId,
      ),
      callback: handle,
    );
    channel.onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: 'members',
      filter: PostgresChangeFilter(
        type: PostgresChangeFilterType.eq,
        column: 'household_id',
        value: householdId,
      ),
      callback: handle,
    );
    channel.subscribe();
    return () {
      _client.removeChannel(channel);
    };
  }

  static Map<String, dynamic> _memberJson(Member member) => {
    'id': member.id,
    'name': member.name,
    'color': member.colorValue,
    'opening_bank_cents': member.openingBankCents,
    'opening_card_cents': member.openingCardCents,
    'opening_date': formatDateKey(member.openingDate),
    'sort_order': member.sortOrder,
    'archived': member.archived,
    'email': member.email,
  };

  static Map<String, dynamic> _entryJson(LedgerEntry entry) => {
    'id': entry.id,
    'member_id': entry.memberId,
    'paid_by_member_id': entry.paidByMemberId,
    'date': formatDateKey(entry.date),
    'particulars': entry.particulars,
    'type': entry.type.name,
    'account': entry.account.name,
    'amount_cents': entry.amountCents,
    'category': entry.category,
    'note': entry.note,
    'receipt_storage_path': entry.receiptStoragePath,
    'created_at': entry.createdAt.toUtc().toIso8601String(),
  };

  static Member _memberFromRow(Map<String, dynamic> row) => Member(
    id: row['id'] as String,
    name: row['name'] as String,
    colorValue: (row['color'] as num).toInt(),
    openingBankCents: (row['opening_bank_cents'] as num?)?.toInt() ?? 0,
    openingCardCents: (row['opening_card_cents'] as num?)?.toInt() ?? 0,
    openingDate: parseDateKey(row['opening_date'] as String),
    sortOrder: (row['sort_order'] as num?)?.toInt() ?? 0,
    archived: row['archived'] == true,
    email: row['email'] as String?,
  );

  static LedgerEntry _entryFromRow(Map<String, dynamic> row) => LedgerEntry(
    id: row['id'] as String,
    memberId: row['member_id'] as String,
    paidByMemberId: row['paid_by_member_id'] as String?,
    date: parseDateKey(row['date'] as String),
    particulars: row['particulars'] as String,
    type: EntryType.fromStorage(row['type'] as String),
    account: LedgerAccount.fromStorage(row['account'] as String),
    amountCents: (row['amount_cents'] as num).toInt(),
    category: row['category'] as String?,
    note: row['note'] as String?,
    receiptStoragePath: row['receipt_storage_path'] as String?,
    createdAt:
        DateTime.tryParse((row['created_at'] as String?) ?? '')?.toLocal() ??
        DateTime.now(),
  );
}
