import 'package:flutter/material.dart';

import '../models/member.dart';
import '../theme/app_theme.dart';

/// Horizontal pill selector: Everyone | Person A | Person B ...
class MemberFilter extends StatelessWidget {
  const MemberFilter({
    super.key,
    required this.members,
    required this.selectedId,
    required this.onSelected,
  });

  final List<Member> members;
  final String? selectedId;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        children: [
          _Pill(
            label: 'Everyone',
            color: context.palette.primary,
            selected: selectedId == null,
            onTap: () => onSelected(null),
            leading: const Icon(Icons.groups_rounded, size: 15),
          ),
          for (final member in members)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: _Pill(
                label: member.name,
                color: member.color,
                selected: selectedId == member.id,
                onTap: () => onSelected(member.id),
                leading: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: member.color,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.color,
    required this.selected,
    required this.onTap,
    this.leading,
  });

  final String label;
  final Color color;
  final bool selected;
  final VoidCallback onTap;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? color : context.palette.surface,
      borderRadius: BorderRadius.circular(30),
      child: InkWell(
        borderRadius: BorderRadius.circular(30),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: selected ? color : context.palette.line),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (leading != null) ...[
                selected
                    ? ColorFiltered(
                        colorFilter: ColorFilter.mode(
                          Theme.of(context).colorScheme.onPrimary,
                          BlendMode.srcIn,
                        ),
                        child: leading!,
                      )
                    : leading!,
                const SizedBox(width: 7),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: selected ? Theme.of(context).colorScheme.onPrimary : context.palette.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
