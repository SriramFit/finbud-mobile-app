import '../models/ledger_entry.dart';
import '../models/member.dart';
import 'cloud_config.dart';
import 'cloud_models.dart';

/// Opaque handle returned by [CloudBackend.subscribeToHousehold]. Call it to
/// stop listening.
typedef CloudRealtimeSubscription = void Function();

/// Everything [CloudSync] needs from a backend. [SupabaseBackend] implements it
/// in production; tests swap in a fake.
abstract class CloudBackend {
  /// Restores a stored login session, if there is one.
  Future<void> initialize();

  CloudSession? get session;

  Future<CloudSession> signUp(String email, String password);

  Future<CloudSession> signInWithPassword(String email, String password);

  /// Sends a password reset email to [email].
  Future<void> resetPasswordForEmail(String email);

  /// Updates the current user's password.
  Future<void> updatePassword(String newPassword);

  Future<void> signOut();

  Future<HouseholdInfo?> currentHousehold();

  Future<List<HouseholdInvite>> pendingInvites();

  Future<HouseholdInfo> createHousehold(String name);
  Future<void> updateHouseholdCurrency(String householdId, String currencyCode);

  Future<void> acceptInvite(String inviteId);

  Future<void> declineInvite(String inviteId);

  Future<void> leaveHousehold();

  /// Returns the invite id for [email].
  Future<String> inviteByEmail(String email);

  Future<RemoteLedger> downloadLedger(String householdId);

  /// Replaces the remote ledger in one transaction. Used for the first upload,
  /// sample data and erase-everything.
  Future<void> replaceLedger(
    String householdId, {
    required List<Member> members,
    required List<LedgerEntry> entries,
  });

  Future<void> upsertMember(String householdId, Member member);

  Future<void> deleteMember(String householdId, String memberId);

  Future<void> upsertEntry(String householdId, LedgerEntry entry);

  Future<void> deleteEntry(String householdId, String entryId);

  /// Listens for realtime changes to this household's ledger. [onChange] is
  /// called (debounced by the caller) whenever a row changes.
  CloudRealtimeSubscription subscribeToHousehold(
    String householdId,
    void Function() onChange,
  );

  /// Custom household categories (shared).
  Future<List<HouseholdCategory>> downloadCategories(String householdId);

  Future<void> upsertCategory(String householdId, HouseholdCategory category);

  Future<void> deleteCategory(String householdId, HouseholdCategory category);

  /// Household budgets (shared).
  Future<List<HouseholdBudget>> downloadBudgets(String householdId);

  Future<void> upsertBudget(String householdId, HouseholdBudget budget);

  Future<void> deleteBudget(String householdId, String budgetId);

  /// Household recurring rules (shared).
  Future<List<HouseholdRecurringRule>> downloadRecurringRules(
    String householdId,
  );

  Future<void> upsertRecurringRule(
    String householdId,
    HouseholdRecurringRule rule,
  );

  Future<void> deleteRecurringRule(String householdId, String ruleId);

  /// Receipt image storage (optional).
  Future<String?> uploadReceipt({
    required String householdId,
    required String entryId,
    required String localPath,
  });

  Future<String?> downloadReceipt({
    required String householdId,
    required String storagePath,
  });

  Future<HouseholdProfile?> fetchMyProfile(String householdId, String userId);

  Future<void> upsertMyProfile({
    required String householdId,
    required String userId,
    String? displayName,
    String? phone,
    String? photoStoragePath,
  });

  Future<String?> uploadProfilePhoto({
    required String householdId,
    required String userId,
    required String localPath,
  });

  Future<String?> downloadProfilePhoto({
    required String householdId,
    required String storagePath,
  });
}

typedef CloudBackendFactory = Future<CloudBackend> Function(CloudConfig config);
