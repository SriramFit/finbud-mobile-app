import '../models/ledger_entry.dart';
import '../models/member.dart';
import '../models/month_summary.dart';
import '../utils/dates.dart';

/// Pure balance engine. All figures are derived; nothing is stored on disk
/// except the entries themselves and each member's opening balances.
class LedgerMath {
  const LedgerMath._();

  /// Rolls a member forward from their opening month to [month], carrying
  /// closing balances across every month in between.
  static MonthSummary summarize({
    required Member member,
    required Iterable<LedgerEntry> entries,
    required MonthKey month,
  }) {
    final own = entries
        .where(
          (entry) =>
              entry.memberId == member.id ||
              (entry.isCardPayment && entry.paidByMemberId == member.id),
        )
        .toList(growable: false);

    var start = MonthKey.of(member.openingDate);
    for (final entry in own) {
      final entryMonth = MonthKey.of(entry.date);
      if (entryMonth < start) start = entryMonth;
    }

    if (month < start) {
      return MonthSummary(
        month: month,
        openingBankCents: 0,
        incomeCents: 0,
        bankExpenseCents: 0,
        cardExpenseCents: 0,
        cardPaymentCents: 0,
        closingBankCents: 0,
        openingCardCents: 0,
        cardDueCents: 0,
      );
    }

    var openingBank = member.openingBankCents;
    var openingCard = member.openingCardCents;
    var cursor = start;

    while (true) {
      var income = 0;
      var bankExpense = 0;
      var cardExpense = 0;
      var cardPaymentForBank = 0; // Payments from this member's bank account
      var cardPaymentForCard = 0; // Payments for this member's card

      for (final entry in own) {
        if (!cursor.contains(entry.date)) continue;
        switch (entry.type) {
          case EntryType.income:
            income += entry.amountCents;
          case EntryType.expense:
            if (entry.account == LedgerAccount.card) {
              cardExpense += entry.amountCents;
            } else {
              bankExpense += entry.amountCents;
            }
          case EntryType.cardPayment:
            // Bank balance: reduced by payments made from this member's bank
            if ((entry.paidByMemberId ?? entry.memberId) == member.id) {
              cardPaymentForBank += entry.amountCents;
            }
            // Card due: reduced by payments for this member's card
            if (entry.memberId == member.id) {
              cardPaymentForCard += entry.amountCents;
            }
        }
      }

      final closingBank =
          openingBank + income - bankExpense - cardPaymentForBank;
      final cardDue = openingCard + cardExpense - cardPaymentForCard;
      final summary = MonthSummary(
        month: cursor,
        openingBankCents: openingBank,
        incomeCents: income,
        bankExpenseCents: bankExpense,
        cardExpenseCents: cardExpense,
        cardPaymentCents: cardPaymentForCard,
        closingBankCents: closingBank,
        openingCardCents: openingCard,
        cardDueCents: cardDue,
      );

      if (cursor == month) return summary;

      openingBank = closingBank;
      openingCard = cardDue;
      cursor = cursor.next;
    }
  }

  static List<LedgerEntry> entriesForMonth(
    Iterable<LedgerEntry> entries,
    MonthKey month,
  ) {
    final list =
        entries
            .where((entry) => month.contains(entry.date))
            .toList(growable: false)
          ..sort(_byDateDescending);
    return list;
  }

  /// Builds the month view used by the UI. When [memberId] is provided the
  /// view only contains that member, which is how the spreadsheet's separate
  /// Per-person columns are reproduced.
  static MonthView buildMonthView({
    required List<Member> members,
    required Iterable<LedgerEntry> entries,
    required MonthKey month,
    String? memberId,
  }) {
    final visible = members
        .where((member) => !member.archived)
        .where((member) => memberId == null || member.id == memberId)
        .toList(growable: false);

    final monthEntries = entriesForMonth(entries, month);

    return MonthView(
      month: month,
      members: [
        for (final member in visible)
          MemberMonth(
            member: member,
            summary: summarize(member: member, entries: entries, month: month),
            entries: monthEntries
                .where(
                  (entry) =>
                      entry.memberId == member.id ||
                      (memberId != null && entry.paidByMemberId == member.id),
                )
                .toList(growable: false),
          ),
      ],
    );
  }

  static int _byDateDescending(LedgerEntry a, LedgerEntry b) {
    final byDate = b.date.compareTo(a.date);
    if (byDate != 0) return byDate;
    return b.createdAt.compareTo(a.createdAt);
  }
}
