import 'package:flutter/material.dart';

import '../models/ledger_entry.dart';
import '../state/ledger_scope.dart';
import '../theme/app_theme.dart';
import '../utils/categories.dart';
import '../utils/dates.dart';
import '../utils/money.dart';
import '../widgets/common.dart';
import '../widgets/entry_tile.dart';
import 'entry_editor_sheet.dart';

class CategoryDetailScreen extends StatelessWidget {
  const CategoryDetailScreen({super.key, required this.categoryName});

  final String categoryName;

  @override
  Widget build(BuildContext context) {
    final state = LedgerScope.of(context);
    final month = state.month;
    final entries = state.entries
        .where((e) => e.type == EntryType.expense && (e.category ?? CategoryInfo.none) == categoryName)
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    final monthEntries = entries.where((e) => month.contains(e.date)).toList();
    final monthTotal = monthEntries.fold<int>(0, (s, e) => s + e.amountCents);

    final months = List.generate(6, (i) {
      final d = DateTime(month.year, month.month - (5 - i), 1);
      return MonthKey(d.year, d.month);
    });
    final trend = [
      for (final m in months)
        _MonthTotal(month: m, cents: entries.where((e) => m.contains(e.date)).fold<int>(0, (s, e) => s + e.amountCents)),
    ];
    final maxCents = trend.fold<int>(0, (m, t) => t.cents > m ? t.cents : m);
    final color = CategoryInfo.colorFor(categoryName);
    final icon = CategoryInfo.iconFor(categoryName);

    return Scaffold(
      appBar: AppBar(title: Text(categoryName)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          SurfaceCard(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
                  child: Icon(icon, color: color),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(month.label, style: TextStyle(fontSize: 12, color: context.palette.muted)),
                      const SizedBox(height: 2),
                      Text(formatMoney(monthTotal), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
                Text('${monthEntries.length} entries', style: TextStyle(color: context.palette.muted)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text('6-month trend', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 10),
          SurfaceCard(
            padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
            child: SizedBox(
              height: 170,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final t in trend)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Text(
                              t.cents == 0 ? '' : formatMoney(t.cents).replaceAll(RegExp(r'\.00$'), ''),
                              style: TextStyle(fontSize: 9, color: context.palette.muted),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            Container(
                              height: maxCents == 0 ? 4 : (110 * (t.cents / maxCents)).clamp(4, 110).toDouble(),
                              decoration: BoxDecoration(
                                color: t.month == month ? color : color.withValues(alpha: 0.35),
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _shortMonth(t.month),
                              style: TextStyle(fontSize: 10, color: t.month == month ? context.palette.ink : context.palette.muted, fontWeight: t.month == month ? FontWeight.w700 : FontWeight.w500),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text('Entries in ${month.label}', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 10),
          if (monthEntries.isEmpty)
            SurfaceCard(
              child: Text('No ${categoryName.toLowerCase()} entries this month.', style: TextStyle(color: context.palette.muted)),
            )
          else
            ...monthEntries.map((entry) {
              final member = state.memberById(entry.memberId);
              if (member == null) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: EntryTile(
                  entry: entry,
                  member: member,
                  showMember: state.memberFilter == null,
                  onTap: () => showEntryEditor(context, entry: entry),
                ),
              );
            }),
        ],
      ),
    );
  }

  static String _shortMonth(MonthKey m) {
    const names = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    return names[m.month - 1];
  }
}

class _MonthTotal {
  const _MonthTotal({required this.month, required this.cents});
  final MonthKey month;
  final int cents;
}
