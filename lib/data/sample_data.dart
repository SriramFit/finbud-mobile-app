import '../models/ledger_entry.dart';
import '../models/member.dart';
import '../utils/dates.dart';

/// A one-tap starter month that mirrors the original family spreadsheet,
/// so the app does not open completely empty on first launch.
class SampleData {
  SampleData._();

  static const priyaId = 'member-priya';
  static const sriId = 'member-sri';

  static List<Member> members(MonthKey month) => [
    Member(
      id: priyaId,
      name: 'Priya',
      colorValue: 0xFF7C5CE0,
      openingBankCents: 744261,
      openingDate: month.start,
      sortOrder: 0,
    ),
    Member(
      id: sriId,
      name: 'Sri',
      colorValue: 0xFF2F86D8,
      openingBankCents: 73438,
      openingDate: month.start,
      sortOrder: 1,
    ),
  ];

  static List<LedgerEntry> entries(MonthKey month) {
    final createdAt = DateTime.now().subtract(const Duration(minutes: 5));
    var index = 0;

    LedgerEntry build({
      required String id,
      required String memberId,
      required int day,
      required String particulars,
      required EntryType type,
      required LedgerAccount account,
      required int cents,
      String? category,
    }) {
      return LedgerEntry(
        id: id,
        memberId: memberId,
        date: DateTime(
          month.year,
          month.month,
          day.clamp(1, month.daysInMonth),
        ),
        particulars: particulars,
        type: type,
        account: account,
        amountCents: cents,
        category: category,
        createdAt: createdAt.add(Duration(seconds: index++)),
      );
    }

    return [
      build(
        id: 'sample-01',
        memberId: priyaId,
        day: 1,
        particulars: 'House rent',
        type: EntryType.expense,
        account: LedgerAccount.bank,
        cents: 185000,
        category: 'Rent',
      ),
      build(
        id: 'sample-02',
        memberId: priyaId,
        day: 1,
        particulars: 'Costco',
        type: EntryType.expense,
        account: LedgerAccount.card,
        cents: 21854,
        category: 'Groceries',
      ),
      build(
        id: 'sample-03',
        memberId: priyaId,
        day: 1,
        particulars: 'Indian Bazaar',
        type: EntryType.expense,
        account: LedgerAccount.card,
        cents: 5678,
        category: 'Groceries',
      ),
      build(
        id: 'sample-04',
        memberId: priyaId,
        day: 1,
        particulars: 'Mountain Warehouse',
        type: EntryType.expense,
        account: LedgerAccount.card,
        cents: 8386,
        category: 'Shopping',
      ),
      build(
        id: 'sample-05',
        memberId: priyaId,
        day: 1,
        particulars: 'Walmart',
        type: EntryType.expense,
        account: LedgerAccount.card,
        cents: 15681,
        category: 'Groceries',
      ),
      build(
        id: 'sample-06',
        memberId: priyaId,
        day: 1,
        particulars: 'Wifi share',
        type: EntryType.expense,
        account: LedgerAccount.bank,
        cents: 1847,
        category: 'Utilities',
      ),
      build(
        id: 'sample-07',
        memberId: priyaId,
        day: 6,
        particulars: 'NS Power',
        type: EntryType.expense,
        account: LedgerAccount.bank,
        cents: 7575,
        category: 'Utilities',
      ),
      build(
        id: 'sample-08',
        memberId: priyaId,
        day: 13,
        particulars: 'Salary for 15 days Nov',
        type: EntryType.income,
        account: LedgerAccount.bank,
        cents: 291533,
        category: 'Salary',
      ),
      build(
        id: 'sample-11',
        memberId: sriId,
        day: 6,
        particulars: 'New Indian Bazaar',
        type: EntryType.expense,
        account: LedgerAccount.card,
        cents: 12255,
        category: 'Groceries',
      ),
      build(
        id: 'sample-12',
        memberId: sriId,
        day: 6,
        particulars: 'Costco',
        type: EntryType.expense,
        account: LedgerAccount.card,
        cents: 10052,
        category: 'Groceries',
      ),
      build(
        id: 'sample-13',
        memberId: sriId,
        day: 13,
        particulars: 'Costco',
        type: EntryType.expense,
        account: LedgerAccount.card,
        cents: 9290,
        category: 'Groceries',
      ),
      build(
        id: 'sample-14',
        memberId: sriId,
        day: 13,
        particulars: 'Walmart',
        type: EntryType.expense,
        account: LedgerAccount.card,
        cents: 5896,
        category: 'Groceries',
      ),
      build(
        id: 'sample-15',
        memberId: sriId,
        day: 13,
        particulars: 'Dollarama',
        type: EntryType.expense,
        account: LedgerAccount.card,
        cents: 3102,
        category: 'Shopping',
      ),
      build(
        id: 'sample-16',
        memberId: sriId,
        day: 13,
        particulars: 'Indian Bazaar',
        type: EntryType.expense,
        account: LedgerAccount.card,
        cents: 3792,
        category: 'Groceries',
      ),
      build(
        id: 'sample-17',
        memberId: sriId,
        day: 13,
        particulars: 'Credit card payment',
        type: EntryType.cardPayment,
        account: LedgerAccount.bank,
        cents: 100000,
        category: 'Card payment',
      ),
    ];
  }
}
