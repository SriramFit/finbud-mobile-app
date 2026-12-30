part of 'entry_editor_sheet.dart';

class _EntryEditorSheetState extends State<EntryEditorSheet> {
  late final AppState _state;
  late final TextEditingController _amount;
  late final TextEditingController _particulars;
  late final TextEditingController _note;

  late _EntryKind _kind;
  late String _memberId;
  String? _paidByMemberId;
  late DateTime _date;
  String? _category;
  String? _receiptPath;
  String? _error;
  bool _saving = false;
  bool _repeatMonthly = false;

  bool get _isEditing => widget.entry != null;

  List<String> get _categories {
    return switch (_kind) {
      _EntryKind.income => _state.categoriesFor(
        income: true,
        cardPayment: false,
      ),
      _EntryKind.expense || _EntryKind.cardSpend => _state.categoriesFor(
        income: false,
        cardPayment: false,
      ),
      _EntryKind.cardBill => _state.categoriesFor(
        income: false,
        cardPayment: true,
      ),
    };
  }

  /// The selected person's bank and card position for the month of the entry.
  MonthSummary? get _selectionSummary {
    final member = _state.memberById(_memberId);
    if (member == null) return null;
    return LedgerMath.summarize(
      member: member,
      entries: _state.entries,
      month: MonthKey.of(_date),
    );
  }

  void _payFullCardDue() {
    final due = _selectionSummary?.cardDueCents ?? 0;
    if (due <= 0) return;
    setState(() => _amount.text = formatMoneyPlain(due));
  }

  /// Switching kind keeps the category when it still applies and otherwise
  /// falls back to the natural default for that kind.
  void _selectKind(_EntryKind kind) {
    setState(() {
      _kind = kind;
      if (_category != null && !_categories.contains(_category)) {
        _category = switch (kind) {
          _EntryKind.income => 'Salary',
          _EntryKind.cardBill => 'Card payment',
          _EntryKind.expense || _EntryKind.cardSpend => null,
        };
      }
      if (kind == _EntryKind.income) {
        _category ??= 'Salary';
      }
      if (kind == _EntryKind.cardBill) {
        _category ??= 'Card payment';
        if (_amount.text.trim().isEmpty) {
          final due = _selectionSummary?.cardDueCents ?? 0;
          if (due > 0) _amount.text = formatMoneyPlain(due);
        }
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _state = LedgerScope.read(context);
    final existing = widget.entry;
    final member =
        widget.member ?? (_state.members.isEmpty ? null : _state.members.first);
    final today = DateTime.now();

    _kind = existing != null
        ? _EntryKind.of(existing.type, existing.account)
        : _EntryKind.of(widget.initialType, widget.initialAccount);
    _memberId = existing?.memberId ?? member?.id ?? '';
    _paidByMemberId = existing?.paidByMemberId;
    _date =
        existing?.date ??
        (MonthKey.of(today) == _state.month
            ? dateOnly(today)
            : DateTime(
                _state.month.year,
                _state.month.month,
                math.min(today.day, _state.month.daysInMonth),
              ));

    final startingCents = existing?.amountCents ?? widget.initialAmountCents;
    _amount = TextEditingController(
      text: startingCents == null ? '' : formatMoneyPlain(startingCents),
    );
    _particulars = TextEditingController(
      text: existing?.particulars ?? widget.initialParticulars ?? '',
    );
    _note = TextEditingController(text: existing?.note ?? '');
    _category = existing?.category;
    _receiptPath = existing?.receiptPath;
    if (_kind == _EntryKind.cardBill &&
        (_category == null || _category!.isEmpty)) {
      _category = 'Card payment';
    }

    if (_state.members.length == 1) {
      _memberId = _state.members.first.id;
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _particulars.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final cents = parseMoneyToCents(_amount.text.trim());
    final particulars = _particulars.text.trim();
    final note = _note.text.trim();

    if (cents == null || cents <= 0) {
      setState(() => _error = 'Enter an amount greater than zero.');
      return;
    }
    if (particulars.isEmpty) {
      setState(() => _error = 'Add a short description for this entry.');
      return;
    }
    if (_memberId.isEmpty) {
      setState(() => _error = 'Choose who this entry belongs to.');
      return;
    }
    if (_kind.isSpending && (_category == null || _category!.isEmpty)) {
      setState(() => _error = 'Choose a category for this expense.');
      return;
    }
    if (_category == 'Other' && note.isEmpty) {
      setState(() => _error = 'Add a note explaining what "Other" was for.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    final entry = LedgerEntry(
      id: widget.entry?.id ?? 'entry-${DateTime.now().microsecondsSinceEpoch}',
      memberId: _memberId,
      paidByMemberId: _kind == _EntryKind.cardBill ? _paidByMemberId : null,
      date: _date,
      particulars: particulars,
      type: _kind.type,
      account: _kind.account,
      amountCents: cents,
      category: _category,
      note: note.isEmpty ? null : note,
      receiptPath: _receiptPath,
      createdAt: widget.entry?.createdAt ?? DateTime.now(),
    );

    try {
      await _state.saveEntry(entry);
      if (!_isEditing && _repeatMonthly) {
        final next = _nextMonthlyRun(_date);
        final rule = RecurringRule(
          id: 'rec-${DateTime.now().microsecondsSinceEpoch}',
          memberId: _memberId,
          paidByMemberId: _kind == _EntryKind.cardBill ? _paidByMemberId : null,
          particulars: particulars,
          type: _kind.type,
          account: _kind.account,
          amountCents: cents,
          category: _category,
          note: note.isEmpty ? null : note,
          frequency: RecurringFrequency.monthly,
          dayOfMonth: _date.day.clamp(1, 31),
          nextRunDate: next,
          isActive: true,
          updatedAt: DateTime.now(),
        );
        await _state.saveRecurringRule(rule);
      }
      if (mounted) {
        final cloud = _state.cloud;
        final syncMessage = cloud == null || !cloud.canSync
            ? 'Saved on this device. Connect a shared household in Settings to sync.'
            : cloud.pendingCount > 0
            ? 'Saved locally. ${cloud.pendingCount} change(s) waiting to sync'
                  '${cloud.error == null ? '.' : ': ${cloud.error}'}'
            : 'Saved and synced';
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Entry saved: ${entry.particulars} - $syncMessage'),
          ),
        );
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Could not save the entry. ${error.toString()}';
      });
    }
  }

  Future<void> _pickReceipt(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final x = await picker.pickImage(source: source, imageQuality: 85, maxWidth: 1600);
      if (x == null) return;
      final dir = await getApplicationDocumentsDirectory();
      final receiptsDir = Directory(p.join(dir.path, 'receipts'));
      if (!await receiptsDir.exists()) await receiptsDir.create(recursive: true);
      final ext = p.extension(x.path).isNotEmpty ? p.extension(x.path) : '.jpg';
      final name = 'receipt_${DateTime.now().microsecondsSinceEpoch}$ext';
      final saved = await File(x.path).copy(p.join(receiptsDir.path, name));
      if (!mounted) return;
      setState(() => _receiptPath = saved.path);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not attach receipt: $e')));
    }
  }

  void _removeReceipt() {
    setState(() => _receiptPath = null);
  }

  void _previewReceipt() {
    final path = _receiptPath;
    if (path == null) return;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppBar(
              title: const Text('Receipt'),
              automaticallyImplyLeading: false,
              actions: [
                IconButton(onPressed: () => Navigator.pop(dialogContext), icon: const Icon(Icons.close_rounded)),
              ],
            ),
            Flexible(child: InteractiveViewer(child: Image.file(File(path), fit: BoxFit.contain))),
          ],
        ),
      ),
    );
  }

  DateTime _nextMonthlyRun(DateTime from) {
    final base = DateTime(from.year, from.month, from.day);
    final nextMonth = base.month == 12 ? 1 : base.month + 1;
    final nextYear = base.month == 12 ? base.year + 1 : base.year;
    final lastDay = DateTime(nextYear, nextMonth + 1, 0).day;
    final day = base.day.clamp(1, lastDay);
    return DateTime(nextYear, nextMonth, day);
  }

  Future<void> _delete() async {
    final entry = widget.entry;
    if (entry == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(
          'Delete entry?',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        content: Text(
          '"${entry.particulars}" will be removed from the ledger.',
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
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    await _state.deleteEntry(entry.id);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2015),
      lastDate: DateTime(DateTime.now().year + 3, 12, 31),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme
              .copyWith(primary: context.palette.primary),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() => _date = dateOnly(picked));
    }
  }

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final available = MediaQuery.sizeOf(context).height - keyboard;
    final maxHeight = available * 0.92;
    final summary = _selectionSummary;
    final memberName = _state.memberById(_memberId)?.name;

    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: Container(
        constraints: BoxConstraints(maxHeight: maxHeight),
        decoration: BoxDecoration(
          color: context.palette.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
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
                            _isEditing ? 'Edit entry' : 'New entry',
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.4,
                            ),
                          ),
                        ),
                        if (_isEditing)
                          IconButton(
                            tooltip: 'Delete entry',
                            onPressed: _saving ? null : _delete,
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              color: context.palette.expense,
                            ),
                          ),
                        IconButton(
                          tooltip: 'Close',
                          onPressed: () => Navigator.of(context).pop(),
                          icon: Icon(
                            Icons.close_rounded,
                            color: context.palette.muted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: _KindTile(
                            key: const Key('entry-kind-expense'),
                            kind: _EntryKind.expense,
                            selected: _kind == _EntryKind.expense,
                            onTap: () => _selectKind(_EntryKind.expense),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _KindTile(
                            key: const Key('entry-kind-income'),
                            kind: _EntryKind.income,
                            selected: _kind == _EntryKind.income,
                            onTap: () => _selectKind(_EntryKind.income),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _KindTile(
                            key: const Key('entry-kind-cardSpend'),
                            kind: _EntryKind.cardSpend,
                            selected: _kind == _EntryKind.cardSpend,
                            onTap: () => _selectKind(_EntryKind.cardSpend),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _KindTile(
                            key: const Key('entry-kind-cardBill'),
                            kind: _EntryKind.cardBill,
                            selected: _kind == _EntryKind.cardBill,
                            onTap: () => _selectKind(_EntryKind.cardBill),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: context.palette.wash,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: context.palette.line),
                      ),
                      child: Row(
                        children: [
                          Text(
                            CurrencyConfig.symbolFor(CurrencyConfig.code),
                            style: TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w700,
                              color: context.palette.muted,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: TextField(
                              key: const Key('entry-amount'),
                              controller: _amount,
                              autofocus: !_isEditing,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(
                                  RegExp(r'[0-9.,]'),
                                ),
                                LengthLimitingTextInputFormatter(12),
                              ],
                              style: const TextStyle(
                                fontSize: 32,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.8,
                              ),
                              decoration: const InputDecoration(
                                hintText: '0.00',
                                filled: false,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                isDense: true,
                                contentPadding: EdgeInsets.symmetric(
                                  vertical: 10,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    const _Label('Description'),
                    TextField(
                      key: const Key('entry-particulars'),
                      controller: _particulars,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        hintText: 'Costco, house rent, salary...',
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (_kind == _EntryKind.cardBill) ...[
                      // Show card owner (read-only info)
                      const _Label('Paying for (card owner)'),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: context.palette.primarySoft,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _state.memberById(_memberId)?.name ?? 'Unknown',
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      const _Label('Pay from (bank account)'),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final member in _state.members)
                            _MemberChip(
                              member: member,
                              selected:
                                  (_paidByMemberId ?? _memberId) == member.id,
                              onTap: () =>
                                  setState(() => _paidByMemberId = member.id),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Select whose bank account pays this card bill.',
                        style: TextStyle(
                          fontSize: 11,
                          color: context.palette.muted,
                        ),
                      ),
                    ] else ...[
                      if (_state.members.length > 1) ...[
                        const _Label('Paid by'),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final member in _state.members)
                              _MemberChip(
                                member: member,
                                selected: member.id == _memberId,
                                onTap: () =>
                                    setState(() => _memberId = member.id),
                              ),
                          ],
                        ),
                      ],
                    ],
                    const SizedBox(height: 16),
                    const _Label('Date'),
                    SurfaceCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      onTap: _pickDate,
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
                              formatDayHeader(_date),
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
                    if (_kind == _EntryKind.income) ...[
                      const SizedBox(height: 10),
                      const InfoNote(
                        text: 'Income is added to the bank account.',
                        icon: Icons.account_balance_outlined,
                      ),
                    ],
                    if (_kind == _EntryKind.cardSpend) ...[
                      const SizedBox(height: 10),
                      const InfoNote(
                        text:
                            'This purchase goes on the credit card and adds to '
                            'the amount that needs to be paid.',
                        icon: Icons.credit_card_rounded,
                      ),
                    ],
                    if (_kind == _EntryKind.cardBill) ...[
                      const SizedBox(height: 14),
                      _CardPaymentPanel(
                        memberName: memberName,
                        bankCents: summary?.closingBankCents,
                        dueCents: summary?.cardDueCents,
                        onPayFull:
                            (summary?.cardDueCents ?? 0) > 0 && !_isEditing
                            ? _payFullCardDue
                            : null,
                      ),
                    ],
                    if (_categories.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      _Label(switch (_kind) {
                        _EntryKind.expense ||
                        _EntryKind.cardSpend => 'Category - required',
                        _EntryKind.cardBill => 'Payment category',
                        _EntryKind.income => 'Category',
                      }),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final name in _categories)
                            _CategoryChip(
                              key: Key('category-$name'),
                              name: name,
                              selected: _category == name,
                              onTap: () => setState(
                                () =>
                                    _category = _category == name ? null : name,
                              ),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 16),
                    _Label(
                      _category == 'Other'
                          ? 'Note - required for Other'
                          : 'Note (optional)',
                    ),
                    TextField(
                      key: const Key('entry-note'),
                      controller: _note,
                      maxLines: 2,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        hintText: _category == 'Other'
                            ? 'What was this "Other" entry for?'
                            : 'Anything worth remembering',
                      ),
                    ),
                    const SizedBox(height: 16),
                    const _Label('Receipt (optional)'),
                    SurfaceCard(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (_receiptPath != null) ...[
                            GestureDetector(
                              onTap: _previewReceipt,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Image.file(
                                  File(_receiptPath!),
                                  height: 140,
                                  width: double.infinity,
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              OutlinedButton.icon(
                                onPressed: () => _pickReceipt(ImageSource.camera),
                                icon: const Icon(Icons.photo_camera_outlined, size: 18),
                                label: Text(_receiptPath == null ? 'Camera' : 'Retake'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => _pickReceipt(ImageSource.gallery),
                                icon: const Icon(Icons.photo_library_outlined, size: 18),
                                label: const Text('Gallery'),
                              ),
                              if (_receiptPath != null)
                                TextButton.icon(
                                  onPressed: _removeReceipt,
                                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                                  label: const Text('Remove'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (!_isEditing) ...[
                      const SizedBox(height: 16),
                      SurfaceCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Repeat monthly',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Auto-create this entry every month on the same day.',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: context.palette.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Switch.adaptive(
                              value: _repeatMonthly,
                              onChanged: (v) =>
                                  setState(() => _repeatMonthly = v),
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
                          color: context.palette.expense.withValues(
                            alpha: 0.08,
                          ),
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
                  ],
                ),
              ),
            ),
            Container(
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: context.palette.line)),
              ),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
              child: FilledButton(
                key: const Key('entry-save'),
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
                    : Text(_isEditing ? 'Save changes' : 'Add entry'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

