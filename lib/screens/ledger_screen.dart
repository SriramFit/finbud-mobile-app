import 'package:flutter/material.dart';

import '../models/ledger_entry.dart';
import '../models/month_summary.dart';
import '../models/member.dart';
import '../state/app_state.dart';
import '../state/ledger_scope.dart';
import '../theme/app_theme.dart';
import '../utils/dates.dart';
import '../utils/money.dart';
import '../widgets/balance_hero.dart';
import '../widgets/common.dart';
import '../widgets/entry_tile.dart';
import '../widgets/member_filter.dart';
import '../widgets/month_switcher.dart';
import 'entry_editor_sheet.dart';
import 'splitwise_quick_add_sheet.dart';

enum _LedgerFilter { all, income, expense, card, bank }

class LedgerScreen extends StatefulWidget {
  const LedgerScreen({super.key});

  @override
  State<LedgerScreen> createState() => _LedgerScreenState();
}

class _LedgerScreenState extends State<LedgerScreen> {
  final _searchController = TextEditingController();
  String _query = '';
  _LedgerFilter _filter = _LedgerFilter.all;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _matchesFilter(LedgerEntry entry) {
    switch (_filter) {
      case _LedgerFilter.all:
        return true;
      case _LedgerFilter.income:
        return entry.type == EntryType.income;
      case _LedgerFilter.expense:
        return entry.type == EntryType.expense;
      case _LedgerFilter.card:
        return entry.account == LedgerAccount.card;
      case _LedgerFilter.bank:
        return entry.account == LedgerAccount.bank;
    }
  }

  bool _matchesQuery(LedgerEntry entry, Map<String, Member> membersById) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return true;
    final member = membersById[entry.memberId]?.name.toLowerCase() ?? '';
    final haystack = [
      entry.particulars,
      entry.category ?? '',
      entry.note ?? '',
      entry.type.label,
      entry.account.label,
      member,
      formatMoney(entry.amountCents),
      formatMoneyPlain(entry.amountCents),
    ].join(' ').toLowerCase();
    return haystack.contains(q);
  }

  List<LedgerEntry> _filteredEntries(
    MonthView view,
    Map<String, Member> membersById,
  ) {
    return view.allEntries
        .where((e) => _matchesFilter(e) && _matchesQuery(e, membersById))
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final state = LedgerScope.of(context);
    final view = state.view;
    final members = state.members;
    final membersById = {for (final member in members) member.id: member};
    final filteredEntries = _filteredEntries(view, membersById);
    final hasActiveSearch =
        _query.trim().isNotEmpty || _filter != _LedgerFilter.all;
    final peopleLabel = members.length == 1
        ? '1 person'
        : '${members.length} people';
    final sharedLedgerSubtitle = state.cloud?.canSync == true
        ? '${state.cloud?.household?.name ?? 'Shared ledger'} • $peopleLabel'
        : 'Local ledger • $peopleLabel';

    return Scaffold(
      backgroundColor: context.palette.background,
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          FloatingActionButton.small(
            heroTag: 'splitwise',
            tooltip: 'Splitwise quick add',
            onPressed: () => showSplitwiseQuickAdd(context),
            backgroundColor: context.palette.surface,
            foregroundColor: const Color(0xFF1E88E5),
            elevation: 2,
            child: const Icon(Icons.group_add_rounded, size: 20),
          ),
          const SizedBox(height: 10),
          FloatingActionButton.extended(
            heroTag: 'add_entry',
            onPressed: () => showEntryEditor(context),
            backgroundColor: context.palette.primary,
            foregroundColor: Theme.of(context).colorScheme.onPrimary,
            elevation: 3,
            icon: const Icon(Icons.add_rounded),
            label: const Text(
              'Add entry',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: context.palette.primary,
          onRefresh: () async {
            await state.cloud?.refresh();
            await state.refreshFromCloud();
          },
          child: ListView(
            padding: const EdgeInsets.only(bottom: 160),
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              ScreenHeader(
                title: 'FinBud',
                subtitle: state.isFiltered
                    ? '${state.filterName}’s account • ${state.month.label}'
                    : sharedLedgerSubtitle,
                actions: [
                  if (state.month != MonthKey.current())
                    IconButton(
                      tooltip: 'Jump to current month',
                      onPressed: state.goToCurrentMonth,
                      icon: const Icon(Icons.today_rounded, size: 21),
                      color: context.palette.muted,
                    ),
                ],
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
              if (members.length > 1) ...[
                const SizedBox(height: 12),
                MemberFilter(
                  members: members,
                  selectedId: state.memberFilter,
                  onSelected: state.selectMember,
                ),
              ],
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: BalanceHero(
                  view: view,
                  scopeLabel: state.filterName ?? 'Everyone',
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    Expanded(
                      child: _QuickStat(
                        label: 'Money in',
                        cents: view.incomeCents,
                        icon: Icons.south_west_rounded,
                        color: context.palette.income,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _QuickStat(
                        label: 'Money out',
                        cents: view.expenseCents,
                        icon: Icons.north_east_rounded,
                        color: context.palette.expense,
                      ),
                    ),
                  ],
                ),
              ),
              SectionHeader(
                title: 'Entries',
                trailing: view.allEntries.isEmpty
                    ? null
                    : Text(
                        hasActiveSearch
                            ? '${filteredEntries.length}/${view.allEntries.length}'
                            : '${view.allEntries.length}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: context.palette.muted,
                        ),
                      ),
              ),
              if (view.allEntries.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: TextField(
                  controller: _searchController,
                  onChanged: (value) => setState(() => _query = value),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'Search entries',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    suffixIcon: _query.trim().isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear search',
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _query = '');
                            },
                            icon: const Icon(Icons.close_rounded, size: 18),
                          ),
                    isDense: true,
                    filled: true,
                    fillColor: context.palette.surface,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: context.palette.line),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(
                        color: context.palette.primary,
                        width: 1.4,
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  children: [
                    for (final filter in _LedgerFilter.values)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(_filterLabel(filter)),
                          selected: _filter == filter,
                          onSelected: (_) => setState(() => _filter = filter),
                          selectedColor: context.palette.primarySoft,
                          backgroundColor: context.palette.surface,
                          side: BorderSide(
                            color: _filter == filter
                                ? context.palette.primary
                                : context.palette.line,
                          ),
                          labelStyle: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: _filter == filter
                                ? context.palette.primary
                                : context.palette.ink,
                          ),
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                    const SizedBox(width: 8),
                  ],
                ),
              ),
              ],
              if (view.allEntries.isEmpty)
                EmptyState(
                  icon: Icons.receipt_long_outlined,
                  title: 'Nothing recorded for ${state.month.label}',
                  message: 'Add an expense or income entry to get started.',
                  actions: [
                    FilledButton.icon(
                      onPressed: () => showEntryEditor(context),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Add entry'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 44),
                      ),
                    ),
                  ],
                )
              else if (filteredEntries.isEmpty)
                EmptyState(
                  icon: Icons.filter_alt_off_rounded,
                  title: 'No matching entries',
                  message: 'Try a different search or filter.',
                  actions: [
                    TextButton(
                      onPressed: () {
                        _searchController.clear();
                        setState(() {
                          _query = '';
                          _filter = _LedgerFilter.all;
                        });
                      },
                      child: const Text('Clear filters'),
                    ),
                  ],
                )
              else
                ..._buildGroups(context, state, view, filteredEntries),
            ],
          ),
        ),
      ),
    );
  }

  String _filterLabel(_LedgerFilter filter) {
    switch (filter) {
      case _LedgerFilter.all:
        return 'All';
      case _LedgerFilter.income:
        return 'Income';
      case _LedgerFilter.expense:
        return 'Expense';
      case _LedgerFilter.card:
        return 'Card';
      case _LedgerFilter.bank:
        return 'Bank';
    }
  }

  List<Widget> _buildGroups(
    BuildContext context,
    AppState state,
    MonthView view,
    List<LedgerEntry> entries,
  ) {
    final groups = <DateTime, List<LedgerEntry>>{};
    for (final entry in entries) {
      groups.putIfAbsent(dateOnly(entry.date), () => []).add(entry);
    }

    final membersById = {for (final member in state.members) member.id: member};
    final showMember = !state.isFiltered;

    return [
      for (final group in groups.entries) ...[
        _DayHeader(date: group.key, entries: group.value),
        for (final entry in group.value)
          Dismissible(
            key: ValueKey(entry.id),
            direction: DismissDirection.endToStart,
            background: Container(
              color: context.palette.expense,
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: 24),
              child: const Icon(
                Icons.delete_outline_rounded,
                color: Colors.white,
              ),
            ),
            confirmDismiss: (_) => _confirmDelete(context, state, entry),
            onDismissed: (_) => _deleteWithUndo(context, state, entry),
            child: EntryTile(
              entry: entry,
              member: membersById[entry.memberId] ?? _fallbackMember(state),
              showMember: showMember,
              onTap: () => showEntryEditor(context, entry: entry),
            ),
          ),
      ],
    ];
  }

  Member _fallbackMember(AppState state) {
    return state.members.isEmpty
        ? Member(
            id: 'unknown',
            name: 'Unknown',
            colorValue: 0xFF8A8F98,
            openingDate: DateTime(2000),
          )
        : state.members.first;
  }

  Future<bool> _confirmDelete(
    BuildContext context,
    AppState state,
    LedgerEntry entry,
  ) async {
    final member = state.memberById(entry.memberId);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(
          'Delete this entry?',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '“${entry.particulars}” • ${formatMoney(entry.amountCents)}',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              '${formatDayHeader(entry.date)}${member == null ? '' : ' • ${member.name}'}'
              '${entry.type == EntryType.expense && entry.account == LedgerAccount.card ? ' • credit card' : ''}',
              style: TextStyle(fontSize: 12.5, color: context.palette.muted),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(
              foregroundColor: context.palette.expense,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _deleteWithUndo(
    BuildContext context,
    AppState state,
    LedgerEntry entry,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    await state.deleteEntry(entry.id);
    messenger.showSnackBar(
      SnackBar(
        content: Text('“${entry.particulars}” deleted'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => state.saveEntry(entry),
        ),
      ),
    );
  }
}

class _QuickStat extends StatelessWidget {
  const _QuickStat({
    required this.label,
    required this.cents,
    required this.icon,
    required this.color,
  });

  final String label;
  final int cents;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.palette.line),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 16, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    color: context.palette.muted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                MoneyText(cents, size: 14.5, color: context.palette.ink),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.date, required this.entries});

  final DateTime date;
  final List<LedgerEntry> entries;

  @override
  Widget build(BuildContext context) {
    final net = entries.fold(0, (sum, entry) => sum + entry.signedCents);
    final hasIncome = entries.any((entry) => entry.isIncome);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
      child: Row(
        children: [
          Text(
            formatDayHeader(date).toUpperCase(),
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.7,
              color: context.palette.muted,
            ),
          ),
          const Spacer(),
          if (net != 0)
            Text(
              '${hasIncome && net > 0 ? '+' : ''}${formatMoney(net)}',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: net >= 0
                    ? context.palette.income
                    : context.palette.muted,
              ),
            ),
        ],
      ),
    );
  }
}
