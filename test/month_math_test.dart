import 'package:flutter_test/flutter_test.dart';

import 'package:finbud/data/sample_data.dart';
import 'package:finbud/domain/ledger_math.dart';
import 'package:finbud/models/ledger_entry.dart';
import 'package:finbud/models/member.dart';
import 'package:finbud/utils/dates.dart';

void main() {
  const month = MonthKey(2026, 11);

  late List<Member> members;
  late List<LedgerEntry> entries;

  setUp(() {
    members = SampleData.members(month);
    entries = SampleData.entries(month);
  });

  Member memberById(String id) =>
      members.firstWhere((member) => member.id == id);

  test('sample month reproduces the spreadsheet totals', () {
    final view = LedgerMath.buildMonthView(
      members: members,
      entries: entries,
      month: month,
    );

    expect(view.expenseCents, 290408); // 2,904.08
    expect(view.incomeCents, 291533); // 2,915.33
    expect(view.netCents, 1125); // 11.25
    expect(view.closingBankCents, 814810); // 8,148.10
    expect(view.cardDueCents, -4014); // -40.14
    expect(view.actualCents, 818824); // 8,188.24
  });

  test('priya and sri keep separate balances', () {
    final priya = LedgerMath.summarize(
      member: memberById(SampleData.priyaId),
      entries: entries,
      month: month,
    );
    final sri = LedgerMath.summarize(
      member: memberById(SampleData.sriId),
      entries: entries,
      month: month,
    );

    expect(
      priya.closingBankCents,
      841372,
    ); // 7,442.61 + salary − rent/wifi/power
    expect(priya.cardDueCents, 51599); // 515.99
    expect(sri.closingBankCents, -26562); // 734.38 − 1,000 payment
    expect(sri.cardDueCents, -55613); // 443.87 − 1,000 payment
  });

  test('balances carry forward into an empty next month', () {
    final november = LedgerMath.buildMonthView(
      members: members,
      entries: entries,
      month: month,
    );
    final december = LedgerMath.buildMonthView(
      members: members,
      entries: entries,
      month: month.next,
    );

    expect(december.incomeCents, 0);
    expect(december.expenseCents, 0);
    expect(december.openingBankCents, november.closingBankCents);
    expect(december.closingBankCents, november.closingBankCents);
    expect(december.cardDueCents, november.cardDueCents);
  });

  test('a card payment moves money without creating a second expense', () {
    final withPayment = [
      LedgerEntry(
        id: 'pay',
        memberId: SampleData.sriId,
        date: DateTime(2026, 11, 20),
        particulars: 'Card payment',
        type: EntryType.cardPayment,
        account: LedgerAccount.bank,
        amountCents: 30000,
        createdAt: DateTime(2026, 11, 20),
      ),
    ];

    final summary = LedgerMath.summarize(
      member: memberById(SampleData.sriId),
      entries: [...entries, ...withPayment],
      month: month,
    );

    expect(summary.expenseCents, 44387);
    expect(summary.cardPaymentCents, 130000);
    expect(summary.closingBankCents, -56562); // 734.38 − 1,300
    expect(summary.cardDueCents, -85613); // 443.87 − 1,300
  });

  test('months before the opening date are empty', () {
    final summary = LedgerMath.summarize(
      member: members.first,
      entries: entries,
      month: const MonthKey(2026, 10),
    );

    expect(summary.actualCents, 0);
    expect(summary.openingBankCents, 0);
    expect(summary.closingBankCents, 0);
  });

  test('filtering by member hides the other person', () {
    final view = LedgerMath.buildMonthView(
      members: members,
      entries: entries,
      month: month,
      memberId: SampleData.priyaId,
    );

    expect(view.members, hasLength(1));
    expect(view.members.single.member.name, 'Priya');
    expect(
      view.allEntries.every((entry) => entry.memberId == SampleData.priyaId),
      isTrue,
    );
    expect(view.actualCents, 841372 - 51599);
  });

  test('entries are grouped newest first', () {
    final view = LedgerMath.buildMonthView(
      members: members,
      entries: entries,
      month: month,
    );
    final dates = view.allEntries.map((entry) => entry.date).toList();

    for (var index = 1; index < dates.length; index++) {
      expect(
        dates[index - 1].isAfter(dates[index]) ||
            dates[index - 1] == dates[index],
        isTrue,
      );
    }
  });
}
