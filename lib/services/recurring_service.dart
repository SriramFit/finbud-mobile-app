import 'package:sqflite/sqflite.dart';

import '../data/app_database.dart';
import '../models/ledger_entry.dart';
import '../models/recurring_rule.dart';
import '../utils/dates.dart';

class RecurringMaterializationResult {
  const RecurringMaterializationResult({
    required this.entries,
    required this.updatedRules,
  });

  final List<LedgerEntry> entries;
  final List<RecurringRule> updatedRules;
}

abstract class RecurringStore {
  Future<List<RecurringRule>> load();
  Future<List<RecurringRule>> loadIncludingDeleted();
  Future<void> save(RecurringRule rule);
  Future<void> delete(String id);
}

class DbRecurringStore implements RecurringStore {
  const DbRecurringStore();

  @override
  Future<List<RecurringRule>> load() async {
    final db = await AppDatabase.instance();
    final rows = await db.query(
      'recurring_rules',
      where: 'deleted_at IS NULL',
      orderBy: 'next_run_date ASC, particulars COLLATE NOCASE ASC',
    );
    return rows.map(RecurringRule.fromMap).toList(growable: false);
  }

  @override
  Future<List<RecurringRule>> loadIncludingDeleted() async {
    final db = await AppDatabase.instance();
    final rows = await db.query(
      'recurring_rules',
      orderBy: 'next_run_date ASC, particulars COLLATE NOCASE ASC',
    );
    return rows.map(RecurringRule.fromMap).toList(growable: false);
  }

  @override
  Future<void> save(RecurringRule rule) async {
    final db = await AppDatabase.instance();
    await db.insert(
      'recurring_rules',
      rule.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> delete(String id) async {
    final db = await AppDatabase.instance();
    final now = DateTime.now().toIso8601String();
    await db.update(
      'recurring_rules',
      {'deleted_at': now, 'updated_at': now},
      where: 'id = ?',
      whereArgs: [id],
    );
  }
}

class MemoryRecurringStore implements RecurringStore {
  final Map<String, RecurringRule> _items = {};

  @override
  Future<List<RecurringRule>> load() async {
    final list = _items.values
        .where((r) => !r.isDeleted)
        .toList(growable: false);
    list.sort((a, b) {
      final byDate = a.nextRunDate.compareTo(b.nextRunDate);
      if (byDate != 0) return byDate;
      return a.particulars.toLowerCase().compareTo(b.particulars.toLowerCase());
    });
    return list;
  }

  @override
  Future<List<RecurringRule>> loadIncludingDeleted() async {
    final list = _items.values.toList(growable: false);
    list.sort((a, b) {
      final byDate = a.nextRunDate.compareTo(b.nextRunDate);
      if (byDate != 0) return byDate;
      return a.particulars.toLowerCase().compareTo(b.particulars.toLowerCase());
    });
    return list;
  }

  @override
  Future<void> save(RecurringRule rule) async {
    _items[rule.id] = rule;
  }

  @override
  Future<void> delete(String id) async {
    final existing = _items[id];
    if (existing == null) return;
    final now = DateTime.now();
    _items[id] = existing.copyWith(deletedAt: now, updatedAt: now);
  }
}

class RecurringService {
  const RecurringService({RecurringStore store = const DbRecurringStore()})
    : _store = store;

  final RecurringStore _store;

  static const int maxCatchUpPerRule = 24;

  Future<List<RecurringRule>> load() => _store.load();

  Future<List<RecurringRule>> loadIncludingDeleted() =>
      _store.loadIncludingDeleted();

  Future<void> save(RecurringRule rule) => _store.save(rule);

  Future<void> delete(String id) => _store.delete(id);

  /// Deterministic entry ID so two synced devices never create duplicates for
  /// the same rule and scheduled occurrence date.
  static String entryIdFor(String ruleId, DateTime date) =>
      'rec_${ruleId}_${formatDateKey(date)}';

  static DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static int daysInMonth(int year, int month) =>
      DateTime(year, month + 1, 0).day;

  /// Advances [from] by one step of [frequency]. For monthly schedules,
  /// [anchorDay] (1–31) is clamped to the target month's last day so Jan 31
  /// becomes Feb 28 (or 29 in a leap year) and returns to Mar 31.
  static DateTime advanceDate({
    required DateTime from,
    required RecurringFrequency frequency,
    required int anchorDay,
  }) {
    final base = dateOnly(from);
    switch (frequency) {
      case RecurringFrequency.weekly:
        return DateTime(base.year, base.month, base.day + 7);
      case RecurringFrequency.biweekly:
        return DateTime(base.year, base.month, base.day + 14);
      case RecurringFrequency.monthly:
        final nextMonth = base.month == 12 ? 1 : base.month + 1;
        final nextYear = base.month == 12 ? base.year + 1 : base.year;
        final clamped = anchorDay.clamp(1, daysInMonth(nextYear, nextMonth));
        return DateTime(nextYear, nextMonth, clamped);
    }
  }

  /// Pure domain helper: computes due [LedgerEntry] items for [rules] up to
  /// [now] (inclusive by date). Skips paused rules and any occurrence whose
  /// deterministic ID already exists in [existingEntryIds].
  RecurringMaterializationResult materializeDue({
    required List<RecurringRule> rules,
    required DateTime now,
    required Set<String> existingEntryIds,
  }) {
    final today = dateOnly(now);
    final createdEntries = <LedgerEntry>[];
    final updatedRules = <RecurringRule>[];

    for (final rule in rules) {
      if (rule.isDeleted || !rule.isActive || rule.amountCents <= 0) continue;

      var cursor = dateOnly(rule.nextRunDate);
      if (cursor.isAfter(today)) continue;

      DateTime? lastGenerated = rule.lastGeneratedDate == null
          ? null
          : dateOnly(rule.lastGeneratedDate!);
      var generatedCount = 0;

      while (!cursor.isAfter(today) && generatedCount < maxCatchUpPerRule) {
        final id = entryIdFor(rule.id, cursor);
        final alreadyGenerated =
            existingEntryIds.contains(id) ||
            (lastGenerated != null && !cursor.isAfter(lastGenerated));
        if (!alreadyGenerated) {
          createdEntries.add(
            LedgerEntry(
              id: id,
              memberId: rule.memberId,
              paidByMemberId: rule.paidByMemberId,
              date: cursor,
              particulars: rule.particulars,
              type: rule.type,
              account: rule.account,
              amountCents: rule.amountCents,
              category: rule.category,
              note: rule.note,
              createdAt: now,
            ),
          );
          lastGenerated = cursor;
        }

        cursor = advanceDate(
          from: cursor,
          frequency: rule.frequency,
          anchorDay: rule.dayOfMonth,
        );
        generatedCount++;
      }

      if (generatedCount > 0) {
        updatedRules.add(
          rule.copyWith(
            nextRunDate: cursor,
            lastGeneratedDate: lastGenerated,
            updatedAt: now,
          ),
        );
      }
    }

    return RecurringMaterializationResult(
      entries: createdEntries,
      updatedRules: updatedRules,
    );
  }
}
