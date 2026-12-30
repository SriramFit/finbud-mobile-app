import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../domain/settlement_math.dart';
import '../services/budget_service.dart';
import '../models/ledger_entry.dart';
import '../models/month_summary.dart';
import '../state/app_state.dart';
import '../state/ledger_scope.dart';
import '../theme/app_theme.dart';
import '../utils/categories.dart';
import '../utils/money.dart';
import '../widgets/common.dart';
import '../widgets/month_switcher.dart';
import 'category_detail_screen.dart';
import 'entry_editor_sheet.dart';

class SummaryScreen extends StatelessWidget {
  const SummaryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = LedgerScope.of(context);
    final view = state.view;
    final scope = state.filterName ?? 'Everyone';

    final categories = _categoryTotals(view);
    final categoryTotal = categories.fold<int>(
      0,
      (sum, item) => sum + item.cents,
    );
    final settlement = computeSettlements(
      entries: state.entries,
      members: state.members,
      month: state.month,
    );
    final budgetStatuses = state.budgetStatuses;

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
              ScreenHeader(
                title: 'Summary',
                subtitle: '${state.month.label} · $scope',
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
                child: _TotalsCard(view: view),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _SavingsCard(view: view),
              ),
              const SectionHeader(title: 'Where the money went'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: categories.isEmpty
                    ? SurfaceCard(
                        child: Row(
                          children: [
                            Icon(
                              Icons.pie_chart_outline_rounded,
                              color: context.palette.muted,
                              size: 20,
                            ),
                            SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'No expenses recorded for this month yet.',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: context.palette.muted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    : SurfaceCard(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                        child: Column(
                          children: [
                            for (final item in categories)
                              _CategoryRow(item: item, total: categoryTotal),
                          ],
                        ),
                      ),
              ),
              const SectionHeader(title: 'By person'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: SurfaceCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  child: Column(
                    children: [
                      for (final member in view.members)
                        _MemberRow(
                          member: member,
                          familyExpense: view.expenseCents,
                        ),
                    ],
                  ),
                ),
              ),
              const SectionHeader(title: 'Budgets'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _BudgetCard(statuses: budgetStatuses),
              ),
              const SectionHeader(title: 'Household settlement'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _SettlementCard(result: settlement, state: state),
              ),
              const SectionHeader(title: 'Last six months'),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                child: SurfaceCard(
                  padding: const EdgeInsets.fromLTRB(14, 16, 14, 10),
                  child: _TrendChart(state: state),
                ),
              ),
              const SizedBox(height: 8),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: InfoNote(
                  text:
                      'Net is income minus expenses. Card payments are transfers, '
                      'so they never appear as spending.',
                  icon: Icons.insights_outlined,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<_CategoryTotal> _categoryTotals(MonthView view) {
    final totals = <String, int>{};
    for (final member in view.members) {
      for (final entry in member.entries) {
        if (entry.type != EntryType.expense) continue;
        final key = entry.category ?? CategoryInfo.none;
        totals[key] = (totals[key] ?? 0) + entry.amountCents;
      }
    }
    final list = [
      for (final item in totals.entries)
        _CategoryTotal(name: item.key, cents: item.value),
    ]..sort((a, b) => b.cents.compareTo(a.cents));
    return list.take(7).toList(growable: false);
  }
}

class _CategoryTotal {
  const _CategoryTotal({required this.name, required this.cents});

  final String name;
  final int cents;

  double shareOf(int total) => total <= 0 ? 0 : cents / total;
}

class _TotalsCard extends StatelessWidget {
  const _TotalsCard({required this.view});

  final MonthView view;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 16),
      child: IntrinsicHeight(
        child: Row(
          children: [
            Expanded(
              child: _Total(
                label: 'Income',
                cents: view.incomeCents,
                color: context.palette.income,
                icon: Icons.south_west_rounded,
              ),
            ),
            VerticalDivider(color: context.palette.line, width: 1),
            Expanded(
              child: _Total(
                label: 'Expenses',
                cents: view.expenseCents,
                color: context.palette.expense,
                icon: Icons.north_east_rounded,
              ),
            ),
            VerticalDivider(color: context.palette.line, width: 1),
            Expanded(
              child: _Total(
                label: 'Net',
                cents: view.netCents,
                color: view.netCents >= 0
                    ? context.palette.primary
                    : context.palette.expense,
                icon: Icons.savings_outlined,
                signed: true,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Total extends StatelessWidget {
  const _Total({
    required this.label,
    required this.cents,
    required this.color,
    required this.icon,
    this.signed = false,
  });

  final String label;
  final int cents;
  final Color color;
  final IconData icon;
  final bool signed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 12, color: color),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: context.palette.muted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: MoneyText(cents, size: 16, color: color, signed: signed),
          ),
        ],
      ),
    );
  }
}

class _SavingsCard extends StatelessWidget {
  const _SavingsCard({required this.view});

  final MonthView view;

  @override
  Widget build(BuildContext context) {
    final rate = view.savingsRate;
    final percent = (rate * 100).round();
    final hasIncome = view.incomeCents > 0;

    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  hasIncome
                      ? (rate >= 0
                            ? 'Kept $percent% of income'
                            : 'Spent ${percent.abs()}% more than income')
                      : 'Add income to see your savings rate',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (hasIncome)
                Text(
                  '${(rate * 100).clamp(0, 100).toStringAsFixed(0)}%',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: context.palette.primary,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: hasIncome ? rate.clamp(0.0, 1.0) : 0,
              minHeight: 8,
              backgroundColor: context.palette.line,
              valueColor: AlwaysStoppedAnimation(
                rate >= 0 ? context.palette.primary : context.palette.expense,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${formatMoney(view.incomeCents)} in · ${formatMoney(view.expenseCents)} out',
            style: TextStyle(fontSize: 11.5, color: context.palette.muted),
          ),
        ],
      ),
    );
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({required this.item, required this.total});

  final _CategoryTotal item;
  final int total;

  @override
  Widget build(BuildContext context) {
    final color = CategoryInfo.colorFor(item.name);
    final icon = CategoryInfo.iconFor(item.name);
    final share = item.shareOf(total);

    return Padding(
      padding: const EdgeInsets.only(bottom: 13),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => CategoryDetailScreen(categoryName: item.name),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              Row(
                children: [
                  Icon(icon, size: 15, color: color),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      item.name,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    '${(share * 100).round()}%',
                    style: TextStyle(
                      fontSize: 11,
                      color: context.palette.muted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 10),
                  MoneyText(item.cents, size: 13, color: context.palette.ink),
                ],
              ),
              const SizedBox(height: 7),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: share.clamp(0.0, 1.0),
                  minHeight: 5,
                  backgroundColor: context.palette.line,
                  valueColor: AlwaysStoppedAnimation(color),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({required this.member, required this.familyExpense});

  final MemberMonth member;
  final int familyExpense;

  @override
  Widget build(BuildContext context) {
    final share = familyExpense <= 0
        ? 0.0
        : member.summary.expenseCents / familyExpense;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: member.member.color.withValues(alpha: 0.14),
            child: Text(
              member.member.initial,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: member.member.color,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        member.member.name,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      '${(share * 100).round()}% of spending',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: context.palette.muted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: share.clamp(0.0, 1.0),
                    minHeight: 5,
                    backgroundColor: context.palette.line,
                    valueColor: AlwaysStoppedAnimation(member.member.color),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'in ${formatMoney(member.summary.incomeCents)} · out ${formatMoney(member.summary.expenseCents)}',
                  style: TextStyle(
                    fontSize: 10.5,
                    color: context.palette.muted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TrendChart extends StatelessWidget {
  const _TrendChart({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final months = state.trend;
    final maxValue = months.fold<int>(
      2,
      (max, month) =>
          math.max(max, math.max(month.incomeCents, month.expenseCents)),
    );

    return Column(
      children: [
        Row(
          children: [
            _LegendDot(color: context.palette.income, label: 'In'),
            const SizedBox(width: 12),
            const _LegendDot(color: Color(0xFFE7A3A3), label: 'Out'),
            const Spacer(),
            Text(
              'up to ${formatMoney(maxValue)}',
              style: TextStyle(fontSize: 10, color: context.palette.muted),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 116,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final month in months)
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => state.selectMonth(month.month),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            _Bar(
                              fraction: month.incomeCents / maxValue,
                              color: month.month == state.month
                                  ? context.palette.income
                                  : const Color(0xFF8FCBB5),
                            ),
                            const SizedBox(width: 3),
                            _Bar(
                              fraction: month.expenseCents / maxValue,
                              color: month.month == state.month
                                  ? context.palette.expense
                                  : const Color(0xFFE7A3A3),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          month.month.shortMonth,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: month.month == state.month
                                ? FontWeight.w800
                                : FontWeight.w500,
                            color: month.month == state.month
                                ? context.palette.ink
                                : context.palette.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.fraction, required this.color});

  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final height = (fraction.clamp(0.0, 1.0) * 78).clamp(2.0, 78.0);
    return Container(
      width: 9,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(4),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            color: context.palette.muted,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _SettlementCard extends StatelessWidget {
  const _SettlementCard({required this.result, required this.state});

  final SettlementResult result;
  final AppState state;

  String _name(String id) => state.memberById(id)?.name ?? 'Someone';

  @override
  Widget build(BuildContext context) {
    if (result.isEmpty) {
      return SurfaceCard(
        child: Row(
          children: [
            Icon(
              Icons.handshake_outlined,
              color: context.palette.muted,
              size: 20,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'No cross-payments to settle this month.',
                style: TextStyle(fontSize: 13, color: context.palette.muted),
              ),
            ),
          ],
        ),
      );
    }

    return SurfaceCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final t in result.transfers) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${_name(t.fromMemberId)} owes ${_name(t.toMemberId)}',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  formatMoney(t.amountCents),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: context.palette.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => showEntryEditor(
                  context,
                  type: EntryType.expense,
                  account: LedgerAccount.bank,
                  amountCents: t.amountCents,
                  particulars: 'Settlement to ${_name(t.toMemberId)}',
                ),
                icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
                label: const Text('Mark settled'),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 40),
                ),
              ),
            ),
            if (t != result.transfers.last)
              Divider(height: 16, color: context.palette.line),
          ],
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 6),
              title: Text(
                'Underlying entries (${result.entries.length})',
                style: TextStyle(
                  fontSize: 12.5,
                  color: context.palette.muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
              children: [
                for (final item in result.entries)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${item.entry.particulars} · ${_name(item.fromMemberId)} → ${_name(item.toMemberId)}',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: context.palette.ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          formatMoney(item.entry.amountCents),
                          style: TextStyle(
                            fontSize: 12.5,
                            color: context.palette.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BudgetCard extends StatelessWidget {
  const _BudgetCard({required this.statuses});

  final List<BudgetStatus> statuses;

  @override
  Widget build(BuildContext context) {
    if (statuses.isEmpty) {
      return SurfaceCard(
        child: Row(
          children: [
            Icon(Icons.speed_rounded, color: context.palette.muted, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'No budgets set. Add category limits in Settings.',
                style: TextStyle(fontSize: 13, color: context.palette.muted),
              ),
            ),
          ],
        ),
      );
    }

    return SurfaceCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: Column(
        children: [
          for (final s in statuses) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    s.budget.category,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  '${formatMoney(s.spentCents)} / ${formatMoney(s.limitCents)}',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: context.palette.muted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: s.ratio.clamp(0, 1).toDouble(),
                minHeight: 8,
                backgroundColor: context.palette.line,
                color: s.crossed100
                    ? context.palette.expense
                    : (s.crossed80
                          ? context.palette.amber
                          : context.palette.primary),
              ),
            ),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}
