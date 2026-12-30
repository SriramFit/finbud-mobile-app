import 'package:finbud/cloud/cloud_backend.dart';
import 'package:finbud/cloud/cloud_config.dart';
import 'package:finbud/cloud/cloud_models.dart';
import 'package:finbud/models/ledger_entry.dart';
import 'package:finbud/models/member.dart';

/// A lightweight in-memory stand-in for Supabase used by tests.
class FakeCloudBackend implements CloudBackend {
  CloudConfig? createdWith;
  CloudSession? fakeSession;
  HouseholdInfo? fakeHousehold;
  List<HouseholdInvite> fakeInvites = [];

  final Map<String, Member> memberMap = {};
  final Map<String, LedgerEntry> entryMap = {};
  final Map<String, HouseholdCategory> categoryMap = {};
  final Map<String, HouseholdBudget> budgetMap = {};
  final Map<String, HouseholdRecurringRule> recurringRuleMap = {};

  List<String> get categoryRows => [
    for (final c in categoryMap.values) '${c.kind}|${c.name}',
  ];

  bool failWrites = false;
  int initializeCount = 0;
  int signOutCount = 0;
  String? lastCodeEmail;
  String? lastCode;
  String? lastInvitedEmail;

  void seedHousehold({String name = 'Our household'}) {
    fakeHousehold = HouseholdInfo(
      id: 'house-1',
      name: name,
      ownerId: fakeSession?.userId ?? 'user-1',
      people: [
        HouseholdPerson(
          userId: fakeSession?.userId ?? 'user-1',
          email: fakeSession?.email ?? 'user@example.com',
          role: 'owner',
        ),
      ],
    );
  }

  final Map<String, String> _passwords = {};

  void seedSession({
    String email = 'user@example.com',
    String password = 'password123',
  }) {
    fakeSession = CloudSession(userId: 'user-1', email: email);
    _passwords[email] = password;
  }

  void _checkWrites() {
    if (failWrites) throw Exception('Network is down');
  }

  @override
  Future<void> initialize() async {
    initializeCount++;
  }

  @override
  CloudSession? get session => fakeSession;

  @override
  Future<CloudSession> signUp(String email, String password) async {
    final address = email.trim();
    if (!address.contains('@')) throw Exception('Enter a valid email address.');
    if (password.length < 6) {
      throw Exception('Password must be at least 6 characters.');
    }
    fakeSession = CloudSession(userId: 'user-1', email: address);
    _passwords[address] = password;
    fakeHousehold = null;
    return fakeSession!;
  }

  @override
  Future<CloudSession> signInWithPassword(String email, String password) async {
    final address = email.trim();
    if (_passwords.containsKey(address) && _passwords[address] != password) {
      throw Exception('Invalid email or password.');
    }
    if (!_passwords.containsKey(address)) {
      _passwords[address] = password;
    }
    fakeSession = CloudSession(userId: 'user-1', email: address);
    return fakeSession!;
  }

  @override
  Future<void> signOut() async {
    signOutCount++;
    fakeSession = null;
    fakeHousehold = null;
  }

  @override
  Future<void> resetPasswordForEmail(String email) async {}

  @override
  Future<void> updatePassword(String newPassword) async {}

  @override
  Future<HouseholdInfo?> currentHousehold() async => fakeHousehold;

  @override
  Future<List<HouseholdInvite>> pendingInvites() async => List.of(fakeInvites);

  @override
  Future<HouseholdInfo> createHousehold(String name) async {
    fakeHousehold = HouseholdInfo(
      id: 'house-1',
      name: name,
      ownerId: fakeSession?.userId ?? 'user-1',
      people: [
        HouseholdPerson(
          userId: fakeSession?.userId ?? 'user-1',
          email: fakeSession?.email ?? 'user@example.com',
          role: 'owner',
        ),
      ],
    );
    return fakeHousehold!;
  }

  @override
  Future<void> updateHouseholdCurrency(String householdId, String currencyCode) async {
    final h = fakeHousehold;
    if (h == null) return;
    fakeHousehold = HouseholdInfo(id: h.id, name: h.name, ownerId: h.ownerId, people: h.people, currencyCode: currencyCode);
  }

  @override
  Future<void> acceptInvite(String inviteId) async {
    fakeInvites.removeWhere((invite) => invite.id == inviteId);
    fakeHousehold = HouseholdInfo(
      id: 'house-2',
      name: 'Shared home',
      ownerId: 'owner-2',
      people: [
        HouseholdPerson(
          userId: fakeSession!.userId,
          email: fakeSession!.email,
          role: 'member',
        ),
      ],
    );
  }

  @override
  Future<void> declineInvite(String inviteId) async {
    fakeInvites.removeWhere((invite) => invite.id == inviteId);
  }

  @override
  Future<void> leaveHousehold() async {
    fakeHousehold = null;
  }

  @override
  Future<String> inviteByEmail(String email) async {
    lastInvitedEmail = email.trim();
    return 'invite-new';
  }

  @override
  Future<RemoteLedger> downloadLedger(String householdId) async {
    return RemoteLedger(
      members: List.of(memberMap.values),
      entries: List.of(entryMap.values),
    );
  }

  @override
  Future<void> replaceLedger(
    String householdId, {
    required List<Member> members,
    required List<LedgerEntry> entries,
  }) async {
    _checkWrites();
    memberMap
      ..clear()
      ..addEntries(members.map((member) => MapEntry(member.id, member)));
    entryMap
      ..clear()
      ..addEntries(entries.map((entry) => MapEntry(entry.id, entry)));
  }

  @override
  Future<void> upsertMember(String householdId, Member member) async {
    _checkWrites();
    memberMap[member.id] = member;
  }

  @override
  Future<void> deleteMember(String householdId, String memberId) async {
    _checkWrites();
    memberMap.remove(memberId);
    entryMap.removeWhere((_, entry) => entry.memberId == memberId);
  }

  @override
  Future<void> upsertEntry(String householdId, LedgerEntry entry) async {
    _checkWrites();
    entryMap[entry.id] = entry;
  }

  @override
  CloudRealtimeSubscription subscribeToHousehold(
    String householdId,
    void Function() onChange,
  ) {
    return () {};
  }

  @override
  Future<void> deleteEntry(String householdId, String entryId) async {
    _checkWrites();
    entryMap.remove(entryId);
  }

  @override
  Future<List<HouseholdCategory>> downloadCategories(String householdId) async {
    return List.of(categoryMap.values);
  }

  @override
  Future<void> upsertCategory(
    String householdId,
    HouseholdCategory category,
  ) async {
    _checkWrites();
    categoryMap['${category.kind}::${category.name.toLowerCase()}'] = category;
  }

  @override
  Future<void> deleteCategory(
    String householdId,
    HouseholdCategory category,
  ) async {
    _checkWrites();
    categoryMap.remove('${category.kind}::${category.name.toLowerCase()}');
  }

  @override
  Future<List<HouseholdBudget>> downloadBudgets(String householdId) async {
    return List.of(budgetMap.values);
  }

  @override
  Future<void> upsertBudget(String householdId, HouseholdBudget budget) async {
    _checkWrites();
    budgetMap[budget.id] = budget;
  }

  @override
  Future<void> deleteBudget(String householdId, String budgetId) async {
    _checkWrites();
    budgetMap.remove(budgetId);
  }

  @override
  Future<List<HouseholdRecurringRule>> downloadRecurringRules(
    String householdId,
  ) async {
    return List.of(recurringRuleMap.values);
  }

  @override
  Future<void> upsertRecurringRule(
    String householdId,
    HouseholdRecurringRule rule,
  ) async {
    _checkWrites();
    recurringRuleMap[rule.id] = rule;
  }

  @override
  Future<void> deleteRecurringRule(String householdId, String ruleId) async {
    _checkWrites();
    recurringRuleMap.remove(ruleId);
  }

  @override
  Future<String?> uploadReceipt({
    required String householdId,
    required String entryId,
    required String localPath,
  }) async {
    return '$householdId/$entryId';
  }

  @override
  Future<String?> downloadReceipt({
    required String householdId,
    required String storagePath,
  }) async {
    return null;
  }

  HouseholdProfile? fakeProfile;

  @override
  Future<HouseholdProfile?> fetchMyProfile(String householdId, String userId) async => fakeProfile;

  @override
  Future<void> upsertMyProfile({
    required String householdId,
    required String userId,
    String? displayName,
    String? phone,
    String? photoStoragePath,
  }) async {
    fakeProfile = HouseholdProfile(
      userId: userId,
      displayName: displayName,
      phone: phone,
      photoStoragePath: photoStoragePath,
      updatedAt: DateTime.now().toUtc(),
    );
  }

  @override
  Future<String?> uploadProfilePhoto({required String householdId, required String userId, required String localPath}) async => 'profiles/$householdId/$userId.jpg';

  @override
  Future<String?> downloadProfilePhoto({required String householdId, required String storagePath}) async => null;
}
