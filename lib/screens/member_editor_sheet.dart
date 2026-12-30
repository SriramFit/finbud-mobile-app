import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/member.dart';
import '../state/app_state.dart';
import '../state/ledger_scope.dart';
import '../theme/app_theme.dart';
import '../utils/dates.dart';
import '../utils/money.dart';
import '../widgets/common.dart';

Future<void> showMemberEditor(BuildContext context, {Member? member}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => MemberEditorSheet(member: member),
  );
}

class MemberEditorSheet extends StatefulWidget {
  const MemberEditorSheet({super.key, this.member});

  final Member? member;

  @override
  State<MemberEditorSheet> createState() => _MemberEditorSheetState();
}

class _MemberEditorSheetState extends State<MemberEditorSheet> {
  late final AppState _state;
  late final TextEditingController _name;
  late final TextEditingController _bank;
  late final TextEditingController _card;
  late final TextEditingController _email;

  late int _colorValue;
  late DateTime _openingDate;
  String? _error;
  bool _saving = false;

  bool get _isEditing => widget.member != null;

  @override
  void initState() {
    super.initState();
    _state = LedgerScope.read(context);
    final member = widget.member;
    _name = TextEditingController(text: member?.name ?? '');
    _email = TextEditingController(text: member?.email ?? '');
    _bank = TextEditingController(
      text: member == null || member.openingBankCents == 0
          ? ''
          : formatMoneyPlain(member.openingBankCents),
    );
    _card = TextEditingController(
      text: member == null || member.openingCardCents == 0
          ? ''
          : formatMoneyPlain(member.openingCardCents),
    );
    _colorValue =
        member?.colorValue ??
        AppColors
            .memberPalette[_state.members.length %
                AppColors.memberPalette.length]
            .toARGB32();
    _openingDate = member?.openingDate ?? _state.month.start;
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _bank.dispose();
    _card.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Give this person a name.');
      return;
    }
    final email = _email.text.trim();
    final bank = _bank.text.trim().isEmpty
        ? 0
        : parseMoneyToCents(_bank.text.trim());
    final card = _card.text.trim().isEmpty
        ? 0
        : parseMoneyToCents(_card.text.trim());
    if (bank == null || card == null) {
      setState(() => _error = 'Opening balances must be valid amounts.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      if (_isEditing) {
        await _state.saveMember(
          widget.member!.copyWith(
            name: name,
            colorValue: _colorValue,
            openingBankCents: bank,
            openingCardCents: card,
            openingDate: _openingDate,
            email: email.isEmpty ? null : email,
            clearEmail: email.isEmpty,
          ),
        );
      } else {
        await _state.addMember(
          name: name,
          colorValue: _colorValue,
          openingDate: _openingDate,
          openingBankCents: bank,
          openingCardCents: card,
          email: email.isEmpty ? null : email,
        );
      }
      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${_isEditing ? "Updated" : "Added"}: $name')),
        );
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Could not save. $error';
      });
    }
  }

  Future<void> _delete() async {
    final member = widget.member;
    if (member == null) return;
    if (_state.cloud?.household != null &&
        _state.cloud?.email != null &&
        member.email != null &&
        member.email!.trim().toLowerCase() ==
            _state.cloud!.email!.trim().toLowerCase()) {
      setState(
        () =>
            _error = 'You cannot remove your own person in a shared household.',
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(
          'Remove person?',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        content: Text(
          '“${member.name}” and every entry recorded for them will be deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(
              foregroundColor: context.palette.expense,
            ),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    await _state.deleteMember(member.id);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _pickOpeningDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _openingDate,
      firstDate: DateTime(2015),
      lastDate: DateTime(DateTime.now().year + 3, 12, 31),
      helpText: 'Opening balances start from this month',
    );
    if (picked != null) setState(() => _openingDate = dateOnly(picked));
  }

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.9,
        ),
        decoration: BoxDecoration(
          color: context.palette.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: context.palette.line,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _isEditing ? 'Edit person' : 'Add a person',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                      ),
                    ),
                  ),
                  if (_isEditing &&
                      _state.members.length > 1 &&
                      !(_state.cloud?.household != null &&
                          _state.cloud?.email != null &&
                          widget.member?.email != null &&
                          widget.member!.email!.trim().toLowerCase() ==
                              _state.cloud!.email!.trim().toLowerCase()))
                    IconButton(
                      tooltip: 'Remove person',
                      onPressed: _saving ? null : _delete,
                      icon: Icon(
                        Icons.person_remove_outlined,
                        color: context.palette.expense,
                      ),
                    ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(
                      Icons.close_rounded,
                      color: context.palette.muted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _Label('Name'),
              TextField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(hintText: 'Name'),
              ),
              const SizedBox(height: 12),
              _Label('Email (for shared household)'),
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                decoration: const InputDecoration(hintText: 'name@example.com'),
              ),
              const SizedBox(height: 12),
              _Label('Colour'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final color in AppColors.memberPalette)
                    Semantics(
                      button: true,
                      selected: _colorValue == color.toARGB32(),
                      label: 'Member colour',
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () =>
                            setState(() => _colorValue = color.toARGB32()),
                        child: SizedBox(
                          width: 48,
                          height: 48,
                          child: Center(
                            child: Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: color,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: _colorValue == color.toARGB32()
                                      ? context.palette.ink
                                      : Colors.transparent,
                                  width: 2,
                                ),
                              ),
                              child: _colorValue == color.toARGB32()
                                  ? Icon(
                                      Icons.check_rounded,
                                      size: 17,
                                      color: contrastOnColor(color),
                                    )
                                  : null,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              _Label('Opening bank balance'),
              TextField(
                controller: _bank,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                ],
                decoration: const InputDecoration(
                  prefixText: r'$ ',
                  hintText: '0.00',
                ),
              ),
              const SizedBox(height: 14),
              _Label('Opening credit card balance'),
              TextField(
                controller: _card,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                ],
                decoration: const InputDecoration(
                  prefixText: r'$ ',
                  hintText: '0.00',
                ),
              ),
              const SizedBox(height: 14),
              _Label('Balances start'),
              SurfaceCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                onTap: _pickOpeningDate,
                child: Row(
                  children: [
                    Icon(
                      Icons.event_outlined,
                      size: 17,
                      color: context.palette.muted,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        MonthKey.of(_openingDate).label,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.expand_more_rounded,
                      size: 18,
                      color: context.palette.muted,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const InfoNote(
                text: 'Opening balances are the starting point; every month after this one carries the balance forward automatically.',
              ),
              if (_error != null) ...[
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: context.palette.expense.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _error!,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: context.palette.expense,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(_isEditing ? 'Save person' : 'Add person'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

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
