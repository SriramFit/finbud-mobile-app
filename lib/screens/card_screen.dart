import 'package:flutter/material.dart';

import '../models/ledger_entry.dart';
import '../models/month_summary.dart';
import '../state/ledger_scope.dart';
import '../theme/app_theme.dart';
import '../utils/dates.dart';
import '../utils/money.dart';
import '../widgets/common.dart';
import '../widgets/entry_tile.dart';
import '../widgets/month_switcher.dart';
import 'entry_editor_sheet.dart';

class CardScreen extends StatelessWidget {
  const CardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = LedgerScope.of(context);
    final view = state.view;
    final members = view.members;

    final cardEntries = <LedgerEntry>[
      for (final member in members)
        for (final entry in member.entries)
          if (entry.account == LedgerAccount.card || entry.isCardPayment) entry,
    ]..sort((a, b) => b.date.compareTo(a.date));

    final outstanding = members
        .where((member) => member.summary.cardDueCents > 0)
        .length;

    return Scaffold(
      backgroundColor: context.palette.background,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: context.palette.primary,
          onRefresh: () async {
            await state.cloud?.refresh();
            await state.refreshFromCloud();
          },
          child: ListView(
            padding: const EdgeInsets.only(bottom: 110),
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              const ScreenHeader(
                title: 'Credit cards',
                subtitle: 'Card spending and what still needs to be paid',
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                child: MonthSwitcher(
                  month: state.month,
                  onPrevious: () => state.shiftMonth(-1),
                  onNext: () => state.shiftMonth(1),
                  onSelect: state.selectMonth,
                ),
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _NeedToPayHero(
                  cents: view.cardDueCents,
                  cards: outstanding,
                  month: state.month,
                ),
              ),
              SectionHeader(
                title: 'People',
                trailing: _Tag(label: state.filterName ?? 'Everyone'),
              ),
              for (final member in members)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: _MemberCardTile(
                    member: member,
                    onPay: () => showEntryEditor(
                      context,
                      member: member.member,
                      type: EntryType.cardPayment,
                      amountCents: member.summary.cardDueCents > 0
                          ? member.summary.cardDueCents
                          : null,
                      particulars:
                          member.member.name.toLowerCase().contains('splitwise')
                          ? 'Splitwise payment'
                          : 'Credit card payment',
                    ),
                    payLabel: member.summary.cardDueCents > 0
                        ? 'Pay ${member.member.name}\'s card'
                        : null,
                  ),
                ),
              SectionHeader(
                title: 'Card activity',
                trailing: cardEntries.isEmpty
                    ? null
                    : _Tag(label: '${cardEntries.length} entries'),
              ),
              if (cardEntries.isEmpty)
                const EmptyState(
                  icon: Icons.credit_card_off_outlined,
                  title: 'No card activity this month',
                  message: 'Expenses recorded against a credit card will appear here, along with any payments you make.',
                )
              else
                for (final entry in cardEntries)
                  EntryTile(
                    entry: entry,
                    member:
                        state.memberById(entry.memberId) ??
                        members.first.member,
                    showMember: !state.isFiltered,
                    onTap: () => showEntryEditor(context, entry: entry),
                  ),
              const SizedBox(height: 18),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: InfoNote(
                  text:
                      'Card due = opening card balance + card expenses − payments. '
                      'Paying the card only moves money from the bank, so it never counts as a second expense.',
                  icon: Icons.calculate_outlined,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w600,
        color: context.palette.muted,
      ),
    );
  }
}

class _NeedToPayHero extends StatelessWidget {
  const _NeedToPayHero({
    required this.cents,
    required this.cards,
    required this.month,
  });

  final int cents;
  final int cards;
  final MonthKey month;

  @override
  Widget build(BuildContext context) {
    final settled = cents <= 0;
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: settled
                ? const [Color(0xFF12856C), Color(0xFF0A5B4A)]
                : const [Color(0xFFB9812A), Color(0xFF8A5A12)],
          ),
        ),
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    settled ? 'CARDS SETTLED' : 'NEED TO PAY',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.1,
                      color: Colors.white.withValues(alpha: 0.8),
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: const Icon(
                    Icons.credit_card_rounded,
                    size: 18,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              formatMoney(cents),
              style: const TextStyle(
                fontSize: 34,
                height: 1.1,
                fontWeight: FontWeight.w800,
                letterSpacing: -1,
                color: Colors.white,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              settled
                  ? 'Nothing outstanding for ${month.label}'
                  : '$cards ${cards == 1 ? 'card' : 'cards'} with a balance · ${month.label}',
              style: TextStyle(
                fontSize: 12.5,
                color: Colors.white.withValues(alpha: 0.85),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MemberCardTile extends StatelessWidget {
  const _MemberCardTile({
    required this.member,
    required this.onPay,
    this.payLabel,
  });

  final MemberMonth member;
  final VoidCallback onPay;
  final String? payLabel;

  @override
  Widget build(BuildContext context) {
    final summary = member.summary;
    final settled = summary.cardDueCents <= 0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.palette.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: context.palette.line),
      ),
      child: Column(
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 19,
                backgroundColor: member.member.color,
                child: Text(
                  member.member.initial,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      member.member.name,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      settled ? 'Nothing due' : 'Payment needed',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: settled
                            ? context.palette.income
                            : context.palette.muted,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  MoneyText(
                    summary.cardDueCents,
                    size: 19,
                    color: settled
                        ? context.palette.income
                        : context.palette.ink,
                  ),
                  Text(
                    'due',
                    style: TextStyle(
                      fontSize: 10.5,
                      color: context.palette.muted,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: context.palette.wash,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _Metric(
                    label: 'Card spends',
                    cents: summary.cardExpenseCents,
                    color: context.palette.expense,
                  ),
                ),
                Container(width: 1, height: 26, color: context.palette.line),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(left: 12),
                    child: _Metric(
                      label: 'Paid this month',
                      cents: summary.cardPaymentCents,
                      color: context.palette.income,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(
                Icons.account_balance_outlined,
                size: 13,
                color: context.palette.muted,
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  'Pays from ${member.member.name}’s bank · ${formatMoney(summary.closingBankCents)} available',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: context.palette.muted,
                  ),
                ),
              ),
            ],
          ),
          if (!settled) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: Key('pay-card-${member.member.id}'),
                onPressed: onPay,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(46),
                ),
                icon: const Icon(Icons.credit_card_rounded, size: 17),
                label: Text(payLabel ?? 'Pay card from bank'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.label,
    required this.cents,
    required this.color,
  });

  final String label;
  final int cents;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 10.5, color: context.palette.muted),
        ),
        const SizedBox(height: 2),
        MoneyText(cents, size: 13.5, color: color),
      ],
    );
  }
}
