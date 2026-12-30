import 'dart:convert';

import 'package:finbud/models/ledger_entry.dart';
import 'package:finbud/utils/statement_pdf.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('StatementPdfBuilder produces a valid PDF document', () async {
    final builder = StatementPdfBuilder();
    final bytes = await builder.build(
      StatementPdfData(
        scope: 'Everyone',
        rangeLabel: 'Dec 1 – Dec 31, 2026',
        openingCents: 817699,
        moneyInCents: 291533,
        moneyOutCents: 194422,
        cardSpendCents: 51599,
        closingCents: 914810,
        rows: [
          LedgerEntry(
            id: 'rent',
            memberId: 'priya',
            date: DateTime(2026, 12, 1),
            particulars: 'House rent',
            type: EntryType.expense,
            account: LedgerAccount.bank,
            amountCents: 185000,
            category: 'Rent',
            createdAt: DateTime(2026, 12, 1),
          ),
        ],
        memberNames: const {'priya': 'Priya'},
      ),
    );

    expect(bytes, isNotEmpty);
    final header = ascii.decode(bytes.sublist(0, 5), allowInvalid: true);
    expect(header, '%PDF-');
    final tail = ascii.decode(
      bytes.sublist(bytes.length - 32 < 0 ? 0 : bytes.length - 32),
      allowInvalid: true,
    );
    expect(tail, contains('%%EOF'));
  });
}
