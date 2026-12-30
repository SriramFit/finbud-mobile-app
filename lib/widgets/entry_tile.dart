import 'package:flutter/material.dart';

import '../models/ledger_entry.dart';
import '../models/member.dart';
import '../theme/app_theme.dart';
import '../utils/categories.dart';
import 'common.dart';

class EntryTile extends StatelessWidget {
  const EntryTile({
    super.key,
    required this.entry,
    required this.member,
    required this.showMember,
    required this.onTap,
  });

  final LedgerEntry entry;
  final Member member;
  final bool showMember;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final category = entry.category;
    final icon = CategoryInfo.iconFor(category);
    final color = CategoryInfo.colorFor(category);

    final Widget amount;
    if (entry.type == EntryType.cardPayment) {
      amount = MoneyText(
        entry.amountCents,
        signed: true,
        color: context.palette.muted,
        size: 14.5,
      );
    } else if (entry.isIncome) {
      amount = MoneyText(
        entry.amountCents,
        signed: true,
        color: context.palette.income,
        size: 15,
      );
    } else {
      amount = MoneyText(
        entry.amountCents,
        signed: true,
        color: context.palette.ink,
        size: 15,
      );
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, size: 20, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.particulars,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        if (showMember) ...[
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: member.color,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            member.name,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: member.color,
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Flexible(
                          child: Text(
                            _subtitle(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: context.palette.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (entry.receiptPath != null) ...[
                        Icon(Icons.attach_file_rounded, size: 14, color: context.palette.muted),
                        const SizedBox(width: 4),
                      ],
                      amount,
                    ],
                  ),
                  if (entry.type == EntryType.cardPayment)
                    Text(
                      'card paid',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: context.palette.muted,
                      ),
                    )
                  else if (entry.account == LedgerAccount.card &&
                      !entry.isIncome)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.credit_card_rounded,
                          size: 10,
                          color: context.palette.muted,
                        ),
                        SizedBox(width: 3),
                        Text(
                          'card',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: context.palette.muted,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _subtitle() {
    final category = entry.category;
    if (category != null && category.isNotEmpty) return category;
    if (entry.isCardPayment) return entry.account.label;
    return 'Uncategorised';
  }
}
