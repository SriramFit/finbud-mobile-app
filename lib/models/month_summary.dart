import '../models/ledger_entry.dart';
import '../models/member.dart';
import '../utils/dates.dart';

/// Balance state for one member over one month.
///
/// The model mirrors the family spreadsheet:
///   opening bank + income - bank expenses - card payments = closing bank
///   opening card + card expenses - card payments           = card due
///   closing bank - card due                                = actual balance
class MonthSummary {
  const MonthSummary({
    required this.month,
    required this.openingBankCents,
    required this.incomeCents,
    required this.bankExpenseCents,
    required this.cardExpenseCents,
    required this.cardPaymentCents,
    required this.closingBankCents,
    required this.openingCardCents,
    required this.cardDueCents,
  });

  final MonthKey month;
  final int openingBankCents;
  final int incomeCents;
  final int bankExpenseCents;
  final int cardExpenseCents;
  final int cardPaymentCents;
  final int closingBankCents;
  final int openingCardCents;
  final int cardDueCents;

  int get expenseCents => bankExpenseCents + cardExpenseCents;

  int get actualCents => closingBankCents - cardDueCents;

  int get netCents => incomeCents - expenseCents;

  /// Savings as a share of income, clamped to a sensible range.
  double get savingsRate {
    if (incomeCents <= 0) return 0;
    return (netCents / incomeCents).clamp(-1.0, 1.0);
  }

  static const empty = MonthSummary(
    month: MonthKey(1970, 1),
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

/// A member's summary plus the entries that make up the month.
class MemberMonth {
  const MemberMonth({
    required this.member,
    required this.summary,
    required this.entries,
  });

  final Member member;
  final MonthSummary summary;
  final List<LedgerEntry> entries;
}

/// Family-wide view for one month. Totals are the sum of every member.
class MonthView {
  const MonthView({required this.month, required this.members});

  final MonthKey month;
  final List<MemberMonth> members;

  bool get isEmpty => members.every((member) => member.entries.isEmpty);

  int get openingBankCents =>
      members.fold(0, (sum, m) => sum + m.summary.openingBankCents);

  int get closingBankCents =>
      members.fold(0, (sum, m) => sum + m.summary.closingBankCents);

  int get incomeCents =>
      members.fold(0, (sum, m) => sum + m.summary.incomeCents);

  int get bankExpenseCents =>
      members.fold(0, (sum, m) => sum + m.summary.bankExpenseCents);

  int get cardExpenseCents =>
      members.fold(0, (sum, m) => sum + m.summary.cardExpenseCents);

  int get cardPaymentCents =>
      members.fold(0, (sum, m) => sum + m.summary.cardPaymentCents);

  int get expenseCents => bankExpenseCents + cardExpenseCents;

  int get netCents => incomeCents - expenseCents;

  int get openingCardCents =>
      members.fold(0, (sum, m) => sum + m.summary.openingCardCents);

  int get cardDueCents =>
      members.fold(0, (sum, m) => sum + m.summary.cardDueCents);

  int get actualCents => closingBankCents - cardDueCents;

  double get savingsRate {
    if (incomeCents <= 0) return 0;
    return (netCents / incomeCents).clamp(-1.0, 1.0);
  }

  /// Entries from every member, newest first and grouped by day when needed.
  List<LedgerEntry> get allEntries {
    final entries = [for (final member in members) ...member.entries];
    entries.sort((a, b) {
      final byDate = b.date.compareTo(a.date);
      if (byDate != 0) return byDate;
      return b.createdAt.compareTo(a.createdAt);
    });
    return entries;
  }

  MemberMonth? memberById(String id) {
    for (final member in members) {
      if (member.member.id == id) return member;
    }
    return null;
  }

  static MonthView empty(MonthKey month) =>
      MonthView(month: month, members: const []);
}
