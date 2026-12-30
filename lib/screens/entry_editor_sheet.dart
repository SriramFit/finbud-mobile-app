import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../domain/ledger_math.dart';
import '../models/ledger_entry.dart';
import '../models/member.dart';
import '../models/month_summary.dart';
import '../models/recurring_rule.dart';
import '../state/app_state.dart';
import '../state/ledger_scope.dart';
import '../theme/app_theme.dart';
import '../utils/categories.dart';
import '../utils/dates.dart';
import '../utils/money.dart';
import '../widgets/common.dart';

part 'entry_editor_widgets.dart';
part 'entry_editor_form.dart';

Future<void> showEntryEditor(
  BuildContext context, {
  LedgerEntry? entry,
  Member? member,
  EntryType type = EntryType.expense,
  LedgerAccount account = LedgerAccount.bank,
  int? amountCents,
  String? particulars,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (context) => EntryEditorSheet(
      entry: entry,
      member: member,
      initialType: type,
      initialAccount: account,
      initialAmountCents: amountCents,
      initialParticulars: particulars,
    ),
  );
}

class EntryEditorSheet extends StatefulWidget {
  const EntryEditorSheet({
    super.key,
    this.entry,
    this.member,
    this.initialType = EntryType.expense,
    this.initialAccount = LedgerAccount.bank,
    this.initialAmountCents,
    this.initialParticulars,
  });

  final LedgerEntry? entry;
  final Member? member;
  final EntryType initialType;
  final LedgerAccount initialAccount;
  final int? initialAmountCents;
  final String? initialParticulars;

  @override
  State<EntryEditorSheet> createState() => _EntryEditorSheetState();
}

/// What the user is recording, in the words of the family spreadsheet:
/// money out of the bank, money in, a purchase made with the credit card, or
/// a payment that settles the card bill from the bank.
enum _EntryKind {
  expense,
  income,
  cardSpend,
  cardBill;

  String get label => switch (this) {
    _EntryKind.expense => 'Expense',
    _EntryKind.income => 'Income',
    _EntryKind.cardSpend => 'Card spend',
    _EntryKind.cardBill => 'Card bill',
  };

  /// A one-line explanation of where the money moves.
  String get hint => switch (this) {
    _EntryKind.expense => 'From the bank',
    _EntryKind.income => 'Into the bank',
    _EntryKind.cardSpend => 'On credit card',
    _EntryKind.cardBill => 'Bank pays the card',
  };

  /// One of these spends money and therefore needs a spending category.
  bool get isSpending =>
      this == _EntryKind.expense || this == _EntryKind.cardSpend;

  EntryType get type => switch (this) {
    _EntryKind.income => EntryType.income,
    _EntryKind.cardBill => EntryType.cardPayment,
    _EntryKind.expense || _EntryKind.cardSpend => EntryType.expense,
  };

  LedgerAccount get account =>
      this == _EntryKind.cardSpend ? LedgerAccount.card : LedgerAccount.bank;

  static _EntryKind of(EntryType type, LedgerAccount account) => switch (type) {
    EntryType.income => _EntryKind.income,
    EntryType.cardPayment => _EntryKind.cardBill,
    EntryType.expense =>
      account == LedgerAccount.card ? _EntryKind.cardSpend : _EntryKind.expense,
  };
}

