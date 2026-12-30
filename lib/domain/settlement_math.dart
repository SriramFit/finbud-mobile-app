import '../models/ledger_entry.dart';
import '../models/member.dart';
import '../utils/dates.dart';

class SettlementTransfer {
  const SettlementTransfer({
    required this.fromMemberId,
    required this.toMemberId,
    required this.amountCents,
  });

  /// The person who owes money.
  final String fromMemberId;

  /// The person who is owed money.
  final String toMemberId;

  /// Net amount owed (positive).
  final int amountCents;
}

class SettlementEntry {
  const SettlementEntry({
    required this.entry,
    required this.fromMemberId,
    required this.toMemberId,
  });

  final LedgerEntry entry;
  final String fromMemberId;
  final String toMemberId;
}

/// Computes net cross-member settlements for [month].
///
/// A cross-payment is an entry where `paidByMemberId` is set and differs from
/// `memberId`: the payer covered the owner's cost, so the owner owes the payer.
SettlementResult computeSettlements({
  required List<LedgerEntry> entries,
  required List<Member> members,
  required MonthKey month,
}) {
  final relevant =
      entries
          .where((e) {
            if (e.date.isBefore(month.start) || e.date.isAfter(month.end)) {
              return false;
            }
            final payer = e.paidByMemberId;
            return payer != null && payer.isNotEmpty && payer != e.memberId;
          })
          .toList(growable: false)
        ..sort((a, b) {
          final byDate = b.date.compareTo(a.date);
          return byDate != 0 ? byDate : b.createdAt.compareTo(a.createdAt);
        });

  // Net per unordered pair.
  final net = <String, int>{};
  for (final e in relevant) {
    final from = e.memberId; // owner owes
    final to = e.paidByMemberId!; // payer is owed
    final key = _pairKey(from, to);
    final sign = from.compareTo(to) < 0 ? 1 : -1;
    net[key] = (net[key] ?? 0) + sign * e.amountCents;
  }

  final transfers = <SettlementTransfer>[];
  for (final entry in net.entries) {
    final amount = entry.value;
    if (amount == 0) {
      continue;
    }
    final parts = entry.key.split('::');
    final a = parts[0];
    final b = parts[1];
    if (amount > 0) {
      transfers.add(
        SettlementTransfer(fromMemberId: a, toMemberId: b, amountCents: amount),
      );
    } else {
      transfers.add(
        SettlementTransfer(
          fromMemberId: b,
          toMemberId: a,
          amountCents: -amount,
        ),
      );
    }
  }

  transfers.sort((a, b) {
    final fromCmp = a.fromMemberId.compareTo(b.fromMemberId);
    return fromCmp != 0 ? fromCmp : a.toMemberId.compareTo(b.toMemberId);
  });

  return SettlementResult(
    transfers: transfers,
    entries: [
      for (final e in relevant)
        SettlementEntry(
          entry: e,
          fromMemberId: e.memberId,
          toMemberId: e.paidByMemberId!,
        ),
    ],
  );
}

String _pairKey(String a, String b) => a.compareTo(b) < 0 ? '$a::$b' : '$b::$a';

class SettlementResult {
  const SettlementResult({required this.transfers, required this.entries});

  final List<SettlementTransfer> transfers;
  final List<SettlementEntry> entries;

  bool get isEmpty => transfers.isEmpty;
}
