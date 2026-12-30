import '../models/ledger_entry.dart';
import '../models/member.dart';

/// Storage contract for the ledger. The app uses SQLite via [LedgerRepository];
/// tests swap in an in-memory implementation.
abstract class LedgerStore {
  Future<List<Member>> loadMembers();

  Future<List<LedgerEntry>> loadEntries();

  Future<void> upsertMember(Member member);

  Future<void> deleteMember(String id);

  Future<void> upsertEntry(LedgerEntry entry);

  Future<void> deleteEntry(String id);

  Future<void> replaceEverything({
    required List<Member> members,
    required List<LedgerEntry> entries,
  });

  Future<void> clearAll({bool keepMembers = false});

  Future<void> addMembersIfEmpty(List<Member> members);

  Future<void> addEntries(List<LedgerEntry> entries);
}
