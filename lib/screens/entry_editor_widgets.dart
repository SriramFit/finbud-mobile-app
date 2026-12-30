part of 'entry_editor_sheet.dart';
class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
          color: context.palette.muted,
        ),
      ),
    );
  }
}

class _KindTile extends StatelessWidget {
  const _KindTile({
    super.key,
    required this.kind,
    required this.selected,
    required this.onTap,
  });

  final _EntryKind kind;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = switch (kind) {
      _EntryKind.expense => context.palette.expense,
      _EntryKind.income => context.palette.income,
      _EntryKind.cardSpend || _EntryKind.cardBill => context.palette.amber,
    };
    final icon = switch (kind) {
      _EntryKind.expense => Icons.arrow_upward_rounded,
      _EntryKind.income => Icons.arrow_downward_rounded,
      _EntryKind.cardSpend => Icons.shopping_bag_outlined,
      _EntryKind.cardBill => Icons.credit_card_rounded,
    };

    return Material(
      color: selected ? color.withValues(alpha: 0.1) : context.palette.wash,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          height: 62,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? color : context.palette.line,
              width: selected ? 1.4 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 18,
                color: selected ? color : context.palette.muted,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      kind.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: selected ? color : context.palette.ink,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      kind.hint,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9.5,
                        color: context.palette.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MemberChip extends StatelessWidget {
  const _MemberChip({
    required this.member,
    required this.selected,
    required this.onTap,
  });

  final Member member;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? member.color.withValues(alpha: 0.12)
          : context.palette.surface,
      borderRadius: BorderRadius.circular(30),
      child: InkWell(
        borderRadius: BorderRadius.circular(30),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(6, 5, 14, 5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(30),
            border: Border.all(
              color: selected ? member.color : context.palette.line,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 11,
                backgroundColor: member.color,
                child: Text(
                  member.initial,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 7),
              Text(
                member.name,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: selected ? member.color : context.palette.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    super.key,
    required this.name,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = CategoryInfo.colorFor(name);
    final icon = CategoryInfo.iconFor(name);

    return Material(
      color: selected ? color.withValues(alpha: 0.12) : context.palette.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: selected ? color : context.palette.line),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 14,
                color: selected ? color : context.palette.muted,
              ),
              const SizedBox(width: 6),
              Text(
                name,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: selected ? color : context.palette.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shows where a card payment moves money from and to, plus the two balances
/// that change: the bank account and the card balance.
class _CardPaymentPanel extends StatelessWidget {
  const _CardPaymentPanel({
    required this.memberName,
    required this.bankCents,
    required this.dueCents,
    required this.onPayFull,
  });

  final String? memberName;
  final int? bankCents;
  final int? dueCents;
  final VoidCallback? onPayFull;

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF8A5A12);
    const line = Color(0xFFDFC58D);

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      decoration: BoxDecoration(
        color: context.palette.amberSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.swap_horiz_rounded, size: 16, color: ink),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${memberName == null ? 'From the bank account' : 'From $memberName\'s bank account'} '
                  'to the credit card. This is a transfer, not a new expense.',
                  style: const TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    color: ink,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          if (bankCents != null || dueCents != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _PaymentFigure(
                    label: 'Bank balance',
                    cents: bankCents ?? 0,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _PaymentFigure(
                    label: 'Card due',
                    cents: dueCents ?? 0,
                    alignEnd: true,
                  ),
                ),
              ],
            ),
          ],
          if (onPayFull != null) ...[
            const SizedBox(height: 4),
            TextButton.icon(
              key: const Key('card-pay-full'),
              onPressed: onPayFull,
              style: TextButton.styleFrom(
                foregroundColor: ink,
                padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 2),
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: const Icon(Icons.done_all_rounded, size: 16),
              label: Text('Use full amount ${formatMoney(dueCents ?? 0)}'),
            ),
          ],
        ],
      ),
    );
  }
}

class _PaymentFigure extends StatelessWidget {
  const _PaymentFigure({
    required this.label,
    required this.cents,
    this.alignEnd = false,
  });

  final String label;
  final int cents;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: alignEnd
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 10.5,
            color: Color(0xFF8A5A12),
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 2),
        MoneyText(
          cents,
          size: 14,
          color: cents < 0 ? context.palette.expense : context.palette.ink,
        ),
      ],
    );
  }
}
