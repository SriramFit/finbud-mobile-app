import 'package:finbud/models/ledger_entry.dart';
import 'package:finbud/models/recurring_rule.dart';
import 'package:finbud/services/recurring_service.dart';
import 'package:flutter_test/flutter_test.dart';

RecurringRule _rule({
  String id = 'r1',
  RecurringFrequency frequency = RecurringFrequency.monthly,
  int dayOfMonth = 31,
  required DateTime nextRunDate,
  DateTime? lastGeneratedDate,
  bool isActive = true,
  int amountCents = 185000,
}) => RecurringRule(
  id: id,
  memberId: 'priya',
  particulars: 'House rent',
  type: EntryType.expense,
  account: LedgerAccount.bank,
  amountCents: amountCents,
  category: 'Rent',
  frequency: frequency,
  dayOfMonth: dayOfMonth,
  nextRunDate: nextRunDate,
  lastGeneratedDate: lastGeneratedDate,
  isActive: isActive,
  updatedAt: DateTime(2026, 1, 1),
);

void main() {
  const service = RecurringService();

  test('monthly advance clamps Jan 31 to Feb 28/29 and restores Mar 31', () {
    final febNonLeap = RecurringService.advanceDate(
      from: DateTime(2026, 1, 31),
      frequency: RecurringFrequency.monthly,
      anchorDay: 31,
    );
    expect(febNonLeap, DateTime(2026, 2, 28));

    final marAfterFeb = RecurringService.advanceDate(
      from: febNonLeap,
      frequency: RecurringFrequency.monthly,
      anchorDay: 31,
    );
    expect(marAfterFeb, DateTime(2026, 3, 31));

    final febLeap = RecurringService.advanceDate(
      from: DateTime(2024, 1, 31),
      frequency: RecurringFrequency.monthly,
      anchorDay: 31,
    );
    expect(febLeap, DateTime(2024, 2, 29));
  });

  test('weekly and biweekly advance by 7 and 14 days', () {
    expect(
      RecurringService.advanceDate(
        from: DateTime(2026, 12, 1),
        frequency: RecurringFrequency.weekly,
        anchorDay: 1,
      ),
      DateTime(2026, 12, 8),
    );
    expect(
      RecurringService.advanceDate(
        from: DateTime(2026, 12, 1),
        frequency: RecurringFrequency.biweekly,
        anchorDay: 1,
      ),
      DateTime(2026, 12, 15),
    );
  });

  test('catches up across multiple missed months and advances nextRunDate', () {
    final result = service.materializeDue(
      rules: [_rule(dayOfMonth: 15, nextRunDate: DateTime(2026, 10, 15))],
      now: DateTime(2026, 12, 20),
      existingEntryIds: const {},
    );

    expect(result.entries.map((e) => e.id).toList(), [
      'rec_r1_2026-10-15',
      'rec_r1_2026-11-15',
      'rec_r1_2026-12-15',
    ]);
    expect(result.updatedRules.single.nextRunDate, DateTime(2027, 1, 15));
    expect(
      result.updatedRules.single.lastGeneratedDate,
      DateTime(2026, 12, 15),
    );
  });

  test('skips paused rules and is idempotent on existing entry IDs', () {
    final paused = _rule(
      id: 'paused',
      nextRunDate: DateTime(2026, 12, 1),
      isActive: false,
    );
    final active = _rule(
      id: 'active',
      dayOfMonth: 1,
      nextRunDate: DateTime(2026, 12, 1),
    );

    final result = service.materializeDue(
      rules: [paused, active],
      now: DateTime(2026, 12, 10),
      existingEntryIds: {'rec_active_2026-12-01'},
    );

    expect(result.entries, isEmpty);
    expect(result.updatedRules.single.id, 'active');
    expect(result.updatedRules.single.nextRunDate, DateTime(2027, 1, 1));
  });
}
