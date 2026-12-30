import 'package:flutter_test/flutter_test.dart';

import 'package:finbud/domain/settlement_math.dart';
import 'package:finbud/models/ledger_entry.dart';
import 'package:finbud/models/member.dart';
import 'package:finbud/utils/dates.dart';

void main() {
  const month = MonthKey(2026, 11);
  final priya = Member(
    id: 'p',
    name: 'Priya',
    colorValue: 0xFF111111,
    openingBankCents: 0,
    openingCardCents: 0,
    openingDate: DateTime(2026, 1, 1),
  );
  final sri = Member(
    id: 's',
    name: 'Sri',
    colorValue: 0xFF222222,
    openingBankCents: 0,
    openingCardCents: 0,
    openingDate: DateTime(2026, 1, 1),
  );
  final members = [priya, sri];

  LedgerEntry entry({
    required String id,
    required String memberId,
    String? paidByMemberId,
    required int amountCents,
    DateTime? date,
  }) {
    return LedgerEntry(
      id: id,
      memberId: memberId,
      paidByMemberId: paidByMemberId,
      date: date ?? DateTime(2026, 11, 10),
      particulars: 'Test',
      type: EntryType.expense,
      account: LedgerAccount.bank,
      amountCents: amountCents,
      category: 'Other',
      createdAt: DateTime(2026, 11, 10),
    );
  }

  test('single cross-payment creates one transfer', () {
    final result = computeSettlements(
      entries: [
        entry(id: '1', memberId: 'p', paidByMemberId: 's', amountCents: 5000),
      ],
      members: members,
      month: month,
    );
    expect(result.transfers, hasLength(1));
    expect(result.transfers.single.fromMemberId, 'p');
    expect(result.transfers.single.toMemberId, 's');
    expect(result.transfers.single.amountCents, 5000);
    expect(result.entries, hasLength(1));
  });

  test('two-way cross-payments net together', () {
    final result = computeSettlements(
      entries: [
        entry(id: '1', memberId: 'p', paidByMemberId: 's', amountCents: 7000),
        entry(id: '2', memberId: 's', paidByMemberId: 'p', amountCents: 2500),
      ],
      members: members,
      month: month,
    );
    expect(result.transfers, hasLength(1));
    expect(result.transfers.single.fromMemberId, 'p');
    expect(result.transfers.single.toMemberId, 's');
    expect(result.transfers.single.amountCents, 4500);
  });

  test('self-paid or null paidBy entries are ignored', () {
    final result = computeSettlements(
      entries: [
        entry(id: '1', memberId: 'p', paidByMemberId: null, amountCents: 1000),
        entry(id: '2', memberId: 'p', paidByMemberId: 'p', amountCents: 2000),
      ],
      members: members,
      month: month,
    );
    expect(result.transfers, isEmpty);
    expect(result.entries, isEmpty);
  });

  test('entries outside selected month are ignored', () {
    final result = computeSettlements(
      entries: [
        entry(
          id: '1',
          memberId: 'p',
          paidByMemberId: 's',
          amountCents: 1000,
          date: DateTime(2026, 10, 31),
        ),
        entry(
          id: '2',
          memberId: 'p',
          paidByMemberId: 's',
          amountCents: 2000,
          date: DateTime(2026, 12, 1),
        ),
      ],
      members: members,
      month: month,
    );
    expect(result.transfers, isEmpty);
  });
}
