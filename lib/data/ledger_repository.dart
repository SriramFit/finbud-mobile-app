import 'package:sqflite/sqflite.dart';

import '../models/ledger_entry.dart';
import '../models/member.dart';
import 'ledger_store.dart';

class LedgerRepository implements LedgerStore {
  LedgerRepository(this._database);

  final Database _database;

  @override
  Future<List<Member>> loadMembers() async {
    final rows = await _database.query(
      'members',
      orderBy: 'sort_order ASC, name ASC',
    );
    return rows.map(Member.fromMap).toList(growable: false);
  }

  @override
  Future<List<LedgerEntry>> loadEntries() async {
    try {
      final rows = await _database.query(
        'entries',
        orderBy: 'date DESC, created_at DESC',
      );
      return rows.map(LedgerEntry.fromMap).toList(growable: false);
    } catch (_) {
      // Fallback: try without paid_by_member_id
      final rows = await _database.rawQuery(
        'SELECT id, member_id, date, particulars, type, account, amount_cents, category, note, created_at FROM entries ORDER BY date DESC, created_at DESC',
      );
      return rows.map(LedgerEntry.fromMap).toList(growable: false);
    }
  }

  @override
  Future<void> upsertMember(Member member) async {
    await _database.insert(
      'members',
      member.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> deleteMember(String id) async {
    await _database.delete('members', where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<void> upsertEntry(LedgerEntry entry) async {
    try {
      await _database.insert(
        'entries',
        entry.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (e) {
      // Fallback: insert without paid_by_member_id (old schema).
      try {
        final map = entry.toMap();
        map.remove('paid_by_member_id');
        await _database.insert(
          'entries',
          map,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      } catch (e2) {
        // ignore: avoid_print
        print('Failed to upsert entry: $e2');
        rethrow;
      }
    }
  }

  @override
  Future<void> deleteEntry(String id) async {
    await _database.delete('entries', where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<void> replaceEverything({
    required List<Member> members,
    required List<LedgerEntry> entries,
  }) async {
    await _database.transaction((txn) async {
      await txn.delete('entries');
      await txn.delete('members');
      for (final member in members) {
        await txn.insert(
          'members',
          member.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final entry in entries) {
        await txn.insert(
          'entries',
          entry.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  @override
  Future<void> clearAll({bool keepMembers = false}) async {
    await _database.transaction((txn) async {
      await txn.delete('entries');
      await txn.delete('bill_reminders');
      await txn.delete('budgets');
      await txn.delete('recurring_rules');
      if (!keepMembers) {
        await txn.delete('members');
      }
    });
  }

  @override
  Future<void> addMembersIfEmpty(List<Member> members) async {
    final count =
        Sqflite.firstIntValue(
          await _database.rawQuery('SELECT COUNT(*) FROM members'),
        ) ??
        0;
    if (count > 0) return;
    final batch = _database.batch();
    for (final member in members) {
      batch.insert(
        'members',
        member.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  @override
  Future<void> addEntries(List<LedgerEntry> entries) async {
    final batch = _database.batch();
    for (final entry in entries) {
      batch.insert(
        'entries',
        entry.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }
}
