import '../models/ledger_entry.dart';
import '../models/member.dart';
import 'ledger_store.dart';

/// In-memory implementation used by widget tests and previews.
class MemoryLedgerStore implements LedgerStore {
  MemoryLedgerStore({List<Member>? members, List<LedgerEntry>? entries})
    : _members = [...?members],
      _entries = [...?entries];

  List<Member> _members;
  List<LedgerEntry> _entries;

  @override
  Future<List<Member>> loadMembers() async {
    final sorted = [..._members]
      ..sort((a, b) {
        final byOrder = a.sortOrder.compareTo(b.sortOrder);
        return byOrder != 0 ? byOrder : a.name.compareTo(b.name);
      });
    return sorted;
  }

  @override
  Future<List<LedgerEntry>> loadEntries() async {
    final sorted = [..._entries]
      ..sort((a, b) {
        final byDate = b.date.compareTo(a.date);
        return byDate != 0 ? byDate : b.createdAt.compareTo(a.createdAt);
      });
    return sorted;
  }

  @override
  Future<void> upsertMember(Member member) async {
    final index = _members.indexWhere((existing) => existing.id == member.id);
    if (index == -1) {
      _members.add(member);
    } else {
      _members[index] = member;
    }
  }

  @override
  Future<void> deleteMember(String id) async {
    _members.removeWhere((member) => member.id == id);
    _entries.removeWhere((entry) => entry.memberId == id);
  }

  @override
  Future<void> upsertEntry(LedgerEntry entry) async {
    final index = _entries.indexWhere((existing) => existing.id == entry.id);
    if (index == -1) {
      _entries.add(entry);
    } else {
      _entries[index] = entry;
    }
  }

  @override
  Future<void> deleteEntry(String id) async {
    _entries.removeWhere((entry) => entry.id == id);
  }

  @override
  Future<void> replaceEverything({
    required List<Member> members,
    required List<LedgerEntry> entries,
  }) async {
    _members = [...members];
    _entries = [...entries];
  }

  @override
  Future<void> clearAll({bool keepMembers = false}) async {
    _entries = [];
    if (!keepMembers) _members = [];
  }

  @override
  Future<void> addMembersIfEmpty(List<Member> members) async {
    if (_members.isEmpty) _members = [...members];
  }

  @override
  Future<void> addEntries(List<LedgerEntry> entries) async {
    _entries = [..._entries, ...entries];
  }
}
