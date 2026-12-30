import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/ledger_entry.dart';
import '../state/app_state.dart';
import '../state/ledger_scope.dart';
import '../theme/app_theme.dart';
import '../utils/categories.dart';
import '../utils/money.dart';
import '../widgets/common.dart';

Future<void> showSplitwiseQuickAdd(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _SplitwiseQuickAddSheet(),
  );
}

class _SplitwiseQuickAddSheet extends StatefulWidget {
  const _SplitwiseQuickAddSheet();

  @override
  State<_SplitwiseQuickAddSheet> createState() =>
      _SplitwiseQuickAddSheetState();
}

class _SplitwiseQuickAddSheetState extends State<_SplitwiseQuickAddSheet> {
  late final AppState _state;
  final _amount = TextEditingController();
  final _note = TextEditingController();
  String? _memberId;
  String _category = 'Splitwise';
  DateTime _date = DateTime.now();
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _state = LedgerScope.read(context);
    if (_state.members.isNotEmpty) {
      _memberId = _state.members.first.id;
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amountText = _amount.text.trim();
    if (amountText.isEmpty) {
      setState(() => _error = 'Enter an amount.');
      return;
    }
    final cents = parseMoneyToCents(amountText);
    if (cents == null || cents <= 0) {
      setState(() => _error = 'Enter a valid amount.');
      return;
    }
    if (_memberId == null) {
      setState(() => _error = 'Select a person.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final entry = LedgerEntry(
        id: 'entry-${DateTime.now().microsecondsSinceEpoch}',
        memberId: _memberId!,
        date: _date,
        particulars: 'Splitwise',
        type: EntryType.expense,
        account: LedgerAccount.card,
        amountCents: cents,
        category: _category,
        note: _note.text.trim().isEmpty ? null : _note.text.trim(),
        createdAt: DateTime.now(),
      );
      await _state.saveEntry(entry);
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
                      'Add Splitwise Expense',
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
              if (members.isEmpty)
                Text(
                  'Add a person first.',
                  style: TextStyle(color: context.palette.muted),
                )
              else ...[
                _Label('Person'),
                DropdownButtonFormField<String>(
                  initialValue: _memberId,
                  decoration: const InputDecoration(),
                  items: [
                    for (final m in members)
                      DropdownMenuItem(value: m.id, child: Text(m.name)),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _memberId = v);
                  },
                ),
                const SizedBox(height: 12),
                _Label('Amount'),
                TextField(
                  controller: _amount,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                  ],
                  decoration: InputDecoration(
                    prefixText: '${CurrencyConfig.symbolFor(CurrencyConfig.code)} ',
                    hintText: '0.00',
                  ),
                  autofocus: true,
                ),
                const SizedBox(height: 12),
                _Label('Category'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final name in CategoryInfo.expenseCategories)
                      ChoiceChip(
                        label: Text(name),
                        selected: _category == name,
                        onSelected: (_) => setState(() => _category = name),
                        selectedColor: context.palette.primarySoft,
                        labelStyle: TextStyle(
                          fontSize: 12,
                          color: _category == name ? context.palette.primary : context.palette.ink,
                          fontWeight: FontWeight.w600,
                        ),
                        side: BorderSide(color: _category == name ? context.palette.primary : context.palette.line),
                        backgroundColor: context.palette.surface,
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                _Label('Note (optional)'),
                TextField(
                  controller: _note,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    hintText: 'What was this for?',
                  ),
                ),
                const SizedBox(height: 12),
                _Label('Date'),
                SurfaceCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _date,
                      firstDate: DateTime(2015),
                      lastDate: DateTime(DateTime.now().year + 3, 12, 31),
                    );
                    if (picked != null) setState(() => _date = picked);
                  },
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
                          '${_date.day}/${_date.month}/${_date.year}',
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
              ],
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
                onPressed: _saving || members.isEmpty ? null : _save,
                child: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Add Splitwise Expense'),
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
