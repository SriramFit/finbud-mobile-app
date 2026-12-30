import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../data/app_database.dart';
import '../models/budget.dart';
import '../models/ledger_entry.dart';
import '../utils/dates.dart';

class BudgetStatus {
  const BudgetStatus({required this.budget, required this.spentCents});

  final Budget budget;
  final int spentCents;

  int get limitCents => budget.monthlyLimitCents;
  int get remainingCents => limitCents - spentCents;
  double get ratio => limitCents <= 0 ? 0 : spentCents / limitCents;
  bool get crossed80 =>
      limitCents > 0 && spentCents >= (limitCents * 0.8).floor();
  bool get crossed100 => limitCents > 0 && spentCents >= limitCents;
}

class BudgetAlert {
  const BudgetAlert({
    required this.budget,
    required this.threshold,
    required this.spentCents,
  });
  final Budget budget;
  final int threshold; // 80 or 100
  final int spentCents;
}

abstract class BudgetStore {
  Future<List<Budget>> load();
  Future<List<Budget>> loadIncludingDeleted();
  Future<void> save(Budget budget);
  Future<void> delete(String id);
}

class DbBudgetStore implements BudgetStore {
  const DbBudgetStore();

  @override
  Future<List<Budget>> load() async {
    final db = await AppDatabase.instance();
    final rows = await db.query(
      'budgets',
      where: 'deleted_at IS NULL',
      orderBy: 'category COLLATE NOCASE ASC',
    );
    return rows.map(Budget.fromMap).toList(growable: false);
  }

  @override
  Future<List<Budget>> loadIncludingDeleted() async {
    final db = await AppDatabase.instance();
    final rows = await db.query(
      'budgets',
      orderBy: 'category COLLATE NOCASE ASC',
    );
    return rows.map(Budget.fromMap).toList(growable: false);
  }

  @override
  Future<void> save(Budget budget) async {
    final db = await AppDatabase.instance();
    await db.insert(
      'budgets',
      budget.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> delete(String id) async {
    final db = await AppDatabase.instance();
    final now = DateTime.now().toIso8601String();
    await db.update(
      'budgets',
      {'deleted_at': now, 'updated_at': now},
      where: 'id = ?',
      whereArgs: [id],
    );
  }
}

class MemoryBudgetStore implements BudgetStore {
  final Map<String, Budget> _items = {};

  @override
  Future<List<Budget>> load() async =>
      _items.values.where((b) => !b.isDeleted).toList(growable: false)..sort(
        (a, b) => a.category.toLowerCase().compareTo(b.category.toLowerCase()),
      );

  @override
  Future<List<Budget>> loadIncludingDeleted() async =>
      _items.values.toList(growable: false)..sort(
        (a, b) => a.category.toLowerCase().compareTo(b.category.toLowerCase()),
      );

  @override
  Future<void> save(Budget budget) async {
    _items[budget.id] = budget;
  }

  @override
  Future<void> delete(String id) async {
    final existing = _items[id];
    if (existing == null) return;
    final now = DateTime.now();
    _items[id] = existing.copyWith(deletedAt: now, updatedAt: now);
  }
}

class BudgetService {
  const BudgetService({BudgetStore store = const DbBudgetStore()})
    : _store = store;

  final BudgetStore _store;

  Future<List<Budget>> load() => _store.load();

  Future<List<Budget>> loadIncludingDeleted() => _store.loadIncludingDeleted();

  Future<void> save(Budget budget) => _store.save(budget);

  Future<void> delete(String id) => _store.delete(id);

  int spentForBudget({
    required Budget budget,
    required List<LedgerEntry> entries,
    required MonthKey month,
  }) {
    var total = 0;
    for (final e in entries) {
      if (e.type != EntryType.expense) continue;
      if (e.date.isBefore(month.start) || e.date.isAfter(month.end)) continue;
      if ((e.category ?? '') != budget.category) continue;
      if (budget.memberId != null && e.memberId != budget.memberId) continue;
      total += e.amountCents;
    }
    return total;
  }

  List<BudgetStatus> statuses({
    required List<Budget> budgets,
    required List<LedgerEntry> entries,
    required MonthKey month,
  }) {
    return [
      for (final b in budgets.where((b) => b.isActive))
        BudgetStatus(
          budget: b,
          spentCents: spentForBudget(budget: b, entries: entries, month: month),
        ),
    ];
  }

  /// Returns newly-crossed thresholds (80/100) that haven't been alerted this month.
  Future<List<BudgetAlert>> newlyCrossedAlerts({
    required List<Budget> budgets,
    required List<LedgerEntry> entries,
    required MonthKey month,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final alerts = <BudgetAlert>[];
    for (final b in budgets.where((b) => b.isActive)) {
      if (b.monthlyLimitCents <= 0) continue;
      final spent = spentForBudget(budget: b, entries: entries, month: month);
      final crossed100 = spent >= b.monthlyLimitCents;
      final crossed80 = spent * 5 >= b.monthlyLimitCents * 4;

      // If we jumped straight past 100%, emit only the 100% alert.
      if (crossed100) {
        final key80 = _alertKey(month: month, budget: b, threshold: 80);
        final key100 = _alertKey(month: month, budget: b, threshold: 100);
        final seen100 = prefs.getBool(key100) == true;
        await prefs.setBool(key80, true);
        if (!seen100) {
          await prefs.setBool(key100, true);
          alerts.add(BudgetAlert(budget: b, threshold: 100, spentCents: spent));
        }
        continue;
      }

      if (crossed80) {
        final key80 = _alertKey(month: month, budget: b, threshold: 80);
        if (prefs.getBool(key80) != true) {
          await prefs.setBool(key80, true);
          alerts.add(BudgetAlert(budget: b, threshold: 80, spentCents: spent));
        }
      }
    }
    return alerts;
  }

  String _alertKey({
    required MonthKey month,
    required Budget budget,
    required int threshold,
  }) {
    final monthKey = '${month.year}-${month.month.toString().padLeft(2, '0')}';
    final scope = budget.memberId ?? 'household';
    return 'budget_alert:$monthKey:${budget.category}:$scope:$threshold';
  }
}
