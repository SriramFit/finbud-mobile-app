import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:finbud/models/budget.dart';
import 'package:finbud/models/ledger_entry.dart';
import 'package:finbud/services/budget_service.dart';
import 'package:finbud/utils/dates.dart';

void main() {
  const month = MonthKey(2026, 11);
  const service = BudgetService();

  LedgerEntry expense({
    required String id,
    required String memberId,
    required String category,
    required int amountCents,
    DateTime? date,
  }) {
    return LedgerEntry(
      id: id,
      memberId: memberId,
      date: date ?? DateTime(2026, 11, 10),
      particulars: 'Test',
      type: EntryType.expense,
      account: LedgerAccount.bank,
      amountCents: amountCents,
      category: category,
      createdAt: DateTime(2026, 11, 10),
    );
  }

  Budget budget({
    String? memberId,
    int limit = 10000,
    String category = 'Groceries',
  }) {
    return Budget(
      id: 'b1',
      memberId: memberId,
      category: category,
      monthlyLimitCents: limit,
      updatedAt: DateTime(2026, 11, 1),
    );
  }

  test('computes spent vs limit and threshold flags', () {
    final b = budget(limit: 10000);
    final entries = [
      expense(id: '1', memberId: 'p', category: 'Groceries', amountCents: 7900),
    ];
    final status = BudgetStatus(
      budget: b,
      spentCents: service.spentForBudget(
        budget: b,
        entries: entries,
        month: month,
      ),
    );
    expect(status.ratio, closeTo(0.79, 0.001));
    expect(status.crossed80, isFalse);
    expect(status.crossed100, isFalse);

    final at80 = BudgetStatus(budget: b, spentCents: 8000);
    expect(at80.crossed80, isTrue);
    expect(at80.crossed100, isFalse);

    final at100 = BudgetStatus(budget: b, spentCents: 10000);
    expect(at100.crossed80, isTrue);
    expect(at100.crossed100, isTrue);
  });

  test('household budget sums all members; per-member budget scopes', () {
    final entries = [
      expense(id: '1', memberId: 'p', category: 'Groceries', amountCents: 3000),
      expense(id: '2', memberId: 's', category: 'Groceries', amountCents: 2000),
    ];
    final household = budget(memberId: null, limit: 10000);
    final priyaOnly = budget(memberId: 'p', limit: 10000);

    expect(
      service.spentForBudget(budget: household, entries: entries, month: month),
      5000,
    );
    expect(
      service.spentForBudget(budget: priyaOnly, entries: entries, month: month),
      3000,
    );
  });

  test('jump straight past 100% emits only 100% alert', () async {
    SharedPreferences.setMockInitialValues({});
    final b = budget(limit: 10000);
    final entries = [
      expense(
        id: '1',
        memberId: 'p',
        category: 'Groceries',
        amountCents: 12000,
      ),
    ];

    final alerts = await service.newlyCrossedAlerts(
      budgets: [b],
      entries: entries,
      month: month,
    );
    expect(alerts.map((a) => a.threshold), [100]);

    final again = await service.newlyCrossedAlerts(
      budgets: [b],
      entries: entries,
      month: month,
    );
    expect(again, isEmpty);
  });

  test('alert deduplication fires once per threshold per month', () async {
    SharedPreferences.setMockInitialValues({});
    final b = budget(limit: 10000);
    final entries = [
      expense(id: '1', memberId: 'p', category: 'Groceries', amountCents: 8500),
    ];

    final first = await service.newlyCrossedAlerts(
      budgets: [b],
      entries: entries,
      month: month,
    );
    expect(first.map((a) => a.threshold), contains(80));
    expect(first.map((a) => a.threshold), isNot(contains(100)));

    final second = await service.newlyCrossedAlerts(
      budgets: [b],
      entries: entries,
      month: month,
    );
    expect(second, isEmpty);

    final at100 = [
      expense(
        id: '1',
        memberId: 'p',
        category: 'Groceries',
        amountCents: 10000,
      ),
    ];
    final third = await service.newlyCrossedAlerts(
      budgets: [b],
      entries: at100,
      month: month,
    );
    expect(third.map((a) => a.threshold), contains(100));
    expect(third.map((a) => a.threshold), isNot(contains(80)));
  });
}
