import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/ledger_entry.dart';
import '../models/member.dart';
import '../state/app_state.dart';
import '../state/ledger_scope.dart';
import '../theme/app_theme.dart';
import '../utils/categories.dart';
import '../utils/dates.dart';
import '../utils/money.dart';
import '../utils/statement_pdf.dart';
import '../widgets/common.dart';
import '../widgets/month_switcher.dart';

enum _StatementPeriod { month, custom }

class StatementScreen extends StatefulWidget {
  const StatementScreen({super.key});

  @override
  State<StatementScreen> createState() => _StatementScreenState();
}

class _StatementScreenState extends State<StatementScreen> {
  _StatementPeriod _period = _StatementPeriod.month;
  String? _memberId;
  late DateTime _start;
  late DateTime _end;

  @override
  void initState() {
    super.initState();
    final today = DateTime.now();
    _start = DateTime(today.year, today.month, 1);
    _end = DateTime(today.year, today.month + 1, 0);
  }

  DateTime _rangeStart(AppState state) => _period == _StatementPeriod.month
      ? dateOnly(state.month.start)
      : dateOnly(_start);

  DateTime _rangeEnd(AppState state) => _period == _StatementPeriod.month
      ? dateOnly(state.month.end)
      : dateOnly(_end);

  String _scopeName(AppState state) {
    if (_memberId == null) return 'Everyone';
    return state.memberById(_memberId)?.name ?? 'Unknown';
  }

  bool _belongsTo(LedgerEntry entry, Member member) =>
      entry.memberId == member.id ||
      (entry.isCardPayment && entry.paidByMemberId == member.id);

  int _bankDelta(LedgerEntry entry, Member member) {
    switch (entry.type) {
      case EntryType.income:
        return entry.amountCents;
      case EntryType.expense:
        return entry.account == LedgerAccount.bank ? -entry.amountCents : 0;
      case EntryType.cardPayment:
        return (entry.paidByMemberId ?? entry.memberId) == member.id
            ? -entry.amountCents
            : 0;
    }
  }

  List<Member> _selectedMembers(AppState state) {
    if (_memberId != null) {
      final member = state.memberById(_memberId);
      return member == null ? const [] : [member];
    }
    return state.members;
  }

  int _openingBank(AppState state, DateTime rangeStart) {
    var total = 0;
    for (final member in _selectedMembers(state)) {
      if (MonthKey.of(rangeStart) < MonthKey.of(member.openingDate)) continue;
      total += member.openingBankCents;
      for (final entry in state.entries) {
        if (!entry.date.isBefore(member.openingDate) ||
            !entry.date.isBefore(rangeStart) ||
            !_belongsTo(entry, member)) {
          continue;
        }
        total += _bankDelta(entry, member);
      }
    }
    return total;
  }

  List<LedgerEntry> _statementEntries(
    AppState state,
    DateTime start,
    DateTime end,
  ) {
    final members = _selectedMembers(state);
    final rows =
        state.entries
            .where((entry) {
              if (entry.date.isBefore(start) || entry.date.isAfter(end))
                return false;
              return members.any((member) => _belongsTo(entry, member));
            })
            .toList(growable: false)
          ..sort((a, b) {
            final byDate = b.date.compareTo(a.date);
            return byDate != 0 ? byDate : b.createdAt.compareTo(a.createdAt);
          });
    return rows;
  }

  Future<void> _pickDate({required bool isStart}) async {
    final initial = isStart ? _start : _end;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _start = dateOnly(picked);
        if (_end.isBefore(_start)) _end = _start;
      } else {
        _end = dateOnly(picked);
        if (_start.isAfter(_end)) _start = _end;
      }
      _period = _StatementPeriod.custom;
    });
  }

  Future<void> _exportCsv(AppState state, List<LedgerEntry> rows) async {
    final memberNames = {
      for (final member in state.members) member.id: member.name,
    };
    final buffer = StringBuffer(
      'Date,Member,Particulars,Type,Account,Category,Amount,Note\n',
    );
    final sorted = [...rows]..sort((a, b) => a.date.compareTo(b.date));
    for (final entry in sorted) {
      buffer.writeln(
        [
          formatDateKey(entry.date),
          _csv(memberNames[entry.memberId] ?? 'Unknown'),
          _csv(entry.particulars),
          entry.type.label,
          entry.account.label,
          _csv(entry.category ?? ''),
          formatMoneyPlain(entry.amountCents),
          _csv(entry.note ?? ''),
        ].join(','),
      );
    }

    Directory directory;
    if (!kIsWeb && Platform.isAndroid) {
      directory =
          await getDownloadsDirectory() ??
          await getExternalStorageDirectory() ??
          await getApplicationDocumentsDirectory();
    } else {
      directory = await getApplicationDocumentsDirectory();
    }
    if (!await directory.exists()) await directory.create(recursive: true);
    final stamp = DateTime.now();
    final fileName =
        'FinBud-statement-${stamp.year}${stamp.month.toString().padLeft(2, '0')}${stamp.day.toString().padLeft(2, '0')}-${stamp.hour.toString().padLeft(2, '0')}${stamp.minute.toString().padLeft(2, '0')}.csv';
    final file = File(p.join(directory.path, fileName));
    await file.writeAsString(buffer.toString());
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      await Share.shareXFiles([XFile(file.path)], text: 'FinBud statement CSV');
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('CSV saved: ${file.path}')));
  }

  Future<void> _exportPdf(
    AppState state,
    List<LedgerEntry> rows,
    DateTime start,
    DateTime end, {
    required int opening,
    required int moneyIn,
    required int moneyOut,
    required int cardSpend,
    required int closing,
  }) async {
    final memberNames = {
      for (final member in state.members) member.id: member.name,
    };
    final data = StatementPdfData(
      scope: _scopeName(state),
      rangeLabel: '${formatDateKey(start)} to ${formatDateKey(end)}',
      openingCents: opening,
      moneyInCents: moneyIn,
      moneyOutCents: moneyOut,
      cardSpendCents: cardSpend,
      closingCents: closing,
      rows: rows,
      memberNames: memberNames,
      scopeMemberId: _memberId,
    );
    final bytes = await StatementPdfBuilder().build(data);

    Directory directory;
    if (!kIsWeb && Platform.isAndroid) {
      directory =
          await getDownloadsDirectory() ??
          await getExternalStorageDirectory() ??
          await getApplicationDocumentsDirectory();
    } else {
      directory = await getApplicationDocumentsDirectory();
    }
    if (!await directory.exists()) await directory.create(recursive: true);
    final stamp = DateTime.now();
    final fileName =
        'FinBud-statement-${stamp.year}${stamp.month.toString().padLeft(2, '0')}${stamp.day.toString().padLeft(2, '0')}-${stamp.hour.toString().padLeft(2, '0')}${stamp.minute.toString().padLeft(2, '0')}.pdf';
    final file = File(p.join(directory.path, fileName));
    await file.writeAsBytes(bytes, flush: true);
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      await Share.shareXFiles([XFile(file.path)], text: 'FinBud statement PDF');
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('PDF saved: ${file.path}')));
  }

  String _csv(String value) {
    if (value.contains(',') || value.contains('"') || value.contains('\n')) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }

  @override
  Widget build(BuildContext context) {
    final state = LedgerScope.of(context);
    final start = _rangeStart(state);
    final end = _rangeEnd(state);
    final rows = _statementEntries(state, start, end);
    final opening = _openingBank(state, start);

    var moneyIn = 0;
    var moneyOut = 0;
    var cardSpend = 0;
    for (final entry in rows) {
      if (entry.type == EntryType.income) {
        if (_memberId == null || entry.memberId == _memberId) {
          moneyIn += entry.amountCents;
        }
      }
      if (entry.type == EntryType.expense &&
          entry.account == LedgerAccount.bank) {
        if (_memberId == null || entry.memberId == _memberId) {
          moneyOut += entry.amountCents;
        }
      }
      if (entry.type == EntryType.cardPayment) {
        final payer = entry.paidByMemberId ?? entry.memberId;
        if (_memberId == null || payer == _memberId) {
          moneyOut += entry.amountCents;
        }
      }
      if (entry.type == EntryType.expense &&
          entry.account == LedgerAccount.card) {
        if (_memberId == null || entry.memberId == _memberId) {
          cardSpend += entry.amountCents;
        }
      }
    }
    final closing = opening + moneyIn - moneyOut;

    final groups = <DateTime, List<LedgerEntry>>{};
    for (final entry in rows) {
      final day = dateOnly(entry.date);
      groups.putIfAbsent(day, () => []).add(entry);
    }

    return Scaffold(
      backgroundColor: context.palette.background,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 28),
          children: [
            ScreenHeader(
              title: 'Statement',
              subtitle: 'Bank-style view for a month or custom range.',
              actions: [
                IconButton(
                  tooltip: 'Export PDF',
                  onPressed: () => _exportPdf(
                    state,
                    rows,
                    start,
                    end,
                    opening: opening,
                    moneyIn: moneyIn,
                    moneyOut: moneyOut,
                    cardSpend: cardSpend,
                    closing: closing,
                  ),
                  icon: const Icon(Icons.picture_as_pdf_outlined),
                ),
                IconButton(
                  tooltip: 'Export CSV',
                  onPressed: () => _exportCsv(state, rows),
                  icon: const Icon(Icons.download_rounded),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('This month'),
                    selected: _period == _StatementPeriod.month,
                    onSelected: (_) =>
                        setState(() => _period = _StatementPeriod.month),
                  ),
                  ChoiceChip(
                    label: const Text('Custom range'),
                    selected: _period == _StatementPeriod.custom,
                    onSelected: (_) =>
                        setState(() => _period = _StatementPeriod.custom),
                  ),
                ],
              ),
            ),
            if (_period == _StatementPeriod.month)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                child: MonthSwitcher(
                  month: state.month,
                  onPrevious: () => state.shiftMonth(-1),
                  onNext: () => state.shiftMonth(1),
                  onSelect: state.selectMonth,
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _pickDate(isStart: true),
                        icon: const Icon(
                          Icons.calendar_today_rounded,
                          size: 16,
                        ),
                        label: Text(formatDateKey(start)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _pickDate(isStart: false),
                        icon: const Icon(Icons.event_rounded, size: 16),
                        label: Text(formatDateKey(end)),
                      ),
                    ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
              child: DropdownButtonFormField<String?>(
                initialValue: _memberId,
                decoration: const InputDecoration(labelText: 'Scope'),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Everyone'),
                  ),
                  for (final member in state.members)
                    DropdownMenuItem<String?>(
                      value: member.id,
                      child: Text(member.name),
                    ),
                ],
                onChanged: (value) => setState(() => _memberId = value),
              ),
            ),
            SectionHeader(title: 'Overview'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: SurfaceCard(
                child: Column(
                  children: [
                    _MetricRow(label: 'Scope', value: _scopeName(state)),
                    _MetricRow(
                      label: 'Opening balance',
                      value: formatMoney(opening),
                    ),
                    _MetricRow(
                      label: 'Money in',
                      value: formatMoney(moneyIn),
                      valueColor: context.palette.income,
                    ),
                    _MetricRow(
                      label: 'Money out (bank + card payments)',
                      value: formatMoney(moneyOut),
                      valueColor: context.palette.expense,
                    ),
                    _MetricRow(
                      label: 'Card spend (not bank out)',
                      value: formatMoney(cardSpend),
                    ),
                    Divider(height: 20, color: context.palette.line),
                    _MetricRow(
                      label: 'Closing balance',
                      value: formatMoney(closing),
                      bold: true,
                    ),
                  ],
                ),
              ),
            ),
            SectionHeader(title: 'Transactions (${rows.length})'),
            if (rows.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: EmptyState(
                  icon: Icons.account_balance_outlined,
                  title: 'No transactions in this range',
                  message: 'Pick another month or range, or add entries from the Ledger tab.',
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: SurfaceCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                        decoration: BoxDecoration(
                          color: context.palette.wash,
                          border: Border(
                            bottom: BorderSide(color: context.palette.line),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Particulars',
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: context.palette.muted,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ),
                            SizedBox(
                              width: 84,
                              child: Text(
                                'Income',
                                textAlign: TextAlign.right,
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: context.palette.muted,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ),
                            SizedBox(
                              width: 84,
                              child: Text(
                                'Expense',
                                textAlign: TextAlign.right,
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: context.palette.muted,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      for (final day in groups.keys) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
                          color: context.palette.wash,
                          child: Text(
                            formatDateKey(day),
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(color: context.palette.muted),
                          ),
                        ),
                        for (final entry in groups[day]!)
                          _StatementRow(
                            entry: entry,
                            memberName:
                                state.memberById(entry.memberId)?.name ??
                                'Unknown',
                            scopeMemberId: _memberId,
                          ),
                        Divider(height: 1, color: context.palette.line),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MetricRow extends StatelessWidget {
  const _MetricRow({
    required this.label,
    required this.value,
    this.valueColor,
    this.bold = false,
  });

  final String label;
  final String value;
  final Color? valueColor;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: 13.5,
      fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
      color: valueColor ?? context.palette.ink,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontSize: 13, color: context.palette.muted),
            ),
          ),
          Text(value, style: style),
        ],
      ),
    );
  }
}

class _StatementRow extends StatelessWidget {
  const _StatementRow({
    required this.entry,
    required this.memberName,
    required this.scopeMemberId,
  });

  final LedgerEntry entry;
  final String memberName;
  final String? scopeMemberId;

  @override
  Widget build(BuildContext context) {
    final isIncome = entry.type == EntryType.income;
    final isOut =
        entry.type == EntryType.expense || entry.type == EntryType.cardPayment;
    final amountStyle = const TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w700,
    );

    // When viewing a specific person, only show money-in/out that belongs to
    // that person's own bank. (A card payment can appear in the list because
    // they own the card but someone else paid it.)
    final showIncome =
        isIncome && (scopeMemberId == null || entry.memberId == scopeMemberId);
    final showOut =
        isOut &&
        (scopeMemberId == null ||
            (entry.type == EntryType.cardPayment
                ? (entry.paidByMemberId ?? entry.memberId) == scopeMemberId
                : entry.memberId == scopeMemberId));

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.particulars,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 2),
                Text(
                  '$memberName \u00b7 ${entry.category ?? CategoryInfo.none} \u00b7 ${entry.account.label}',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: context.palette.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 84,
            child: showIncome
                ? Text(
                    formatMoney(entry.amountCents),
                    textAlign: TextAlign.right,
                    style: amountStyle.copyWith(color: context.palette.income),
                  )
                : const SizedBox.shrink(),
          ),
          SizedBox(
            width: 84,
            child: showOut
                ? Text(
                    formatMoney(entry.amountCents),
                    textAlign: TextAlign.right,
                    style: amountStyle.copyWith(color: context.palette.expense),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}
