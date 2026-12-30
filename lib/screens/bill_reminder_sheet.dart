import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/bill_reminder.dart';
import '../state/app_state.dart';
import '../state/ledger_scope.dart';
import '../theme/app_theme.dart';
import '../utils/money.dart';

Future<void> showBillReminderEditor(
  BuildContext context, {
  BillReminder? reminder,
  String? memberId,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => BillReminderSheet(reminder: reminder, memberId: memberId),
  );
}

class BillReminderSheet extends StatefulWidget {
  const BillReminderSheet({super.key, this.reminder, this.memberId});

  final BillReminder? reminder;
  final String? memberId;

  @override
  State<BillReminderSheet> createState() => _BillReminderSheetState();
}

class _BillReminderSheetState extends State<BillReminderSheet> {
  late final AppState _state;
  late String _selectedMemberId;
  late String _billType;
  late int _dueDay;
  late final TextEditingController _amount;
  bool _saving = false;
  String? _error;

  bool get _isEditing => widget.reminder != null;

  @override
  void initState() {
    super.initState();
    _state = LedgerScope.read(context);
    final r = widget.reminder;
    _selectedMemberId =
        r?.memberId ??
        widget.memberId ??
        (_state.members.isNotEmpty ? _state.members.first.id : '');
    _billType = r?.billType ?? 'creditCard';
    _dueDay = r?.dueDay ?? 1;
    _amount = TextEditingController(
      text: r == null || r.amountCents == 0
          ? ''
          : formatMoneyPlain(r.amountCents),
    );
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_selectedMemberId.isEmpty) {
      setState(() => _error = 'Select a person.');
      return;
    }
    final amount = _amount.text.trim().isEmpty
        ? 0
        : parseMoneyToCents(_amount.text.trim());
    if (amount == null) {
      setState(() => _error = 'Amount must be a valid number.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final reminder = BillReminder(
        id:
            widget.reminder?.id ??
            'bill-${DateTime.now().microsecondsSinceEpoch}',
        memberId: _selectedMemberId,
        billType: _billType,
        dueDay: _dueDay,
        amountCents: amount,
        isActive: true,
      );
      await _state.saveBillReminder(reminder);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Could not save. $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final members = _state.members;

    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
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
                      _isEditing ? 'Edit bill reminder' : 'Add bill reminder',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                      ),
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
              _Label('Person'),
              if (members.isEmpty)
                Text(
                  'Add a person first.',
                  style: TextStyle(color: context.palette.muted),
                )
              else
                DropdownButtonFormField<String>(
                  initialValue: _selectedMemberId,
                  decoration: const InputDecoration(),
                  items: [
                    for (final m in members)
                      DropdownMenuItem(value: m.id, child: Text(m.name)),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _selectedMemberId = v);
                  },
                ),
              const SizedBox(height: 12),
              _Label('Bill type'),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: 'creditCard',
                    label: Text('Credit Card'),
                  ),
                  ButtonSegment(value: 'mobile', label: Text('Mobile')),
                ],
                selected: {_billType},
                onSelectionChanged: (s) => setState(() => _billType = s.first),
              ),
              const SizedBox(height: 12),
              _Label('Due day of month'),
              DropdownButtonFormField<int>(
                initialValue: _dueDay,
                decoration: const InputDecoration(),
                items: [
                  for (int d = 1; d <= 31; d++)
                    DropdownMenuItem(value: d, child: Text('$d')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _dueDay = v);
                },
              ),
              const SizedBox(height: 12),
              _Label('Amount (optional)'),
              TextField(
                controller: _amount,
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
                    : Text(_isEditing ? 'Save reminder' : 'Add reminder'),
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
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: context.palette.muted,
        ),
      ),
    );
  }
}
