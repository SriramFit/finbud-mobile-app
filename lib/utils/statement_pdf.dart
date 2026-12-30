import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/ledger_entry.dart';
import '../utils/dates.dart';
import '../utils/money.dart';

class StatementPdfData {
  const StatementPdfData({
    required this.scope,
    required this.rangeLabel,
    required this.openingCents,
    required this.moneyInCents,
    required this.moneyOutCents,
    required this.cardSpendCents,
    required this.closingCents,
    required this.rows,
    required this.memberNames,
    this.scopeMemberId,
  });

  final String scope;
  final String rangeLabel;
  final int openingCents;
  final int moneyInCents;
  final int moneyOutCents;
  final int cardSpendCents;
  final int closingCents;
  final List<LedgerEntry> rows;
  final Map<String, String> memberNames;
  /// When set, amount/balance columns reflect this member's own bank in/out.
  final String? scopeMemberId;
}

class StatementPdfBuilder {
  Future<List<int>> build(StatementPdfData data) async {
    final doc = pw.Document();
    final font = pw.Font.helvetica();
    final bold = pw.Font.helveticaBold();

    pw.TextStyle style({double size = 9, bool isBold = false, PdfColor? color}) =>
        pw.TextStyle(font: isBold ? bold : font, fontSize: size, color: color);

    final sortedAsc = [...data.rows]..sort((a, b) {
      final byDate = a.date.compareTo(b.date);
      return byDate != 0 ? byDate : a.createdAt.compareTo(b.createdAt);
    });

    // Running bank balance in chronological order.
    var running = data.openingCents;
    final rowsWithBalance = <({LedgerEntry entry, int balanceCents})>[];
    for (final e in sortedAsc) {
      final isIncome = e.type == EntryType.income &&
          (data.scopeMemberId == null || e.memberId == data.scopeMemberId);
      final isBankOut =
          (e.type == EntryType.expense &&
              e.account == LedgerAccount.bank &&
              (data.scopeMemberId == null || e.memberId == data.scopeMemberId)) ||
          (e.type == EntryType.cardPayment &&
              (data.scopeMemberId == null ||
                  (e.paidByMemberId ?? e.memberId) == data.scopeMemberId));
      if (isIncome) running += e.amountCents;
      if (isBankOut) running -= e.amountCents;
      rowsWithBalance.add((entry: e, balanceCents: running));
    }

    // Display newest first (like the sample).
    final display = rowsWithBalance.reversed.toList();

    String description(LedgerEntry e) {
      final member = data.memberNames[e.memberId] ?? 'Unknown';
      final category = e.category ?? 'Uncategorised';
      final account = e.account == LedgerAccount.card ? ' - ${e.account.label.toLowerCase()}' : '';
      return '${e.particulars}\n$member - $category$account';
    }

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (context) => [
          pw.Text('FinBud Statement', style: style(size: 18, isBold: true)),
          pw.SizedBox(height: 4),
          pw.Text('Scope: ${data.scope}', style: style(size: 10, color: PdfColors.grey700)),
          pw.Text('Period: ${data.rangeLabel}', style: style(size: 10, color: PdfColors.grey700)),
          pw.SizedBox(height: 14),
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey300),
              borderRadius: pw.BorderRadius.circular(4),
            ),
            child: pw.Column(children: [
              _summaryRow('Opening balance', formatMoney(data.openingCents), style),
              _summaryRow('Money in', formatMoney(data.moneyInCents), style, valueColor: PdfColors.green800),
              _summaryRow('Money out (bank + card payments)', formatMoney(data.moneyOutCents), style, valueColor: PdfColors.red800),
              _summaryRow('Card spend (not bank out)', formatMoney(data.cardSpendCents), style),
              pw.Divider(color: PdfColors.grey300),
              _summaryRow('Closing balance', formatMoney(data.closingCents), style, bold: true),
            ]),
          ),
          pw.SizedBox(height: 16),
          pw.Text('Transactions (${display.length})', style: style(size: 11, isBold: true)),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headerStyle: style(size: 8, isBold: true),
            cellStyle: style(size: 8),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
            cellAlignment: pw.Alignment.centerLeft,
            cellAlignments: {
              0: pw.Alignment.centerLeft,
              1: pw.Alignment.centerLeft,
              2: pw.Alignment.centerRight,
              3: pw.Alignment.centerRight,
              4: pw.Alignment.centerRight,
            },
            columnWidths: {
              0: const pw.FlexColumnWidth(1.2),
              1: const pw.FlexColumnWidth(2.8),
              2: const pw.FlexColumnWidth(0.9),
              3: const pw.FlexColumnWidth(0.9),
              4: const pw.FlexColumnWidth(1.0),
            },
            headers: const ['DATE', 'DESCRIPTION', 'EXPENSES', 'INCOME', 'BALANCE'],
            data: [
              for (final row in display)
                () {
                  final e = row.entry;
                  final isIncome = e.type == EntryType.income &&
                      (data.scopeMemberId == null || e.memberId == data.scopeMemberId);
                  final isExpense = e.type != EntryType.income &&
                      (data.scopeMemberId == null ||
                          (e.type == EntryType.cardPayment
                              ? (e.paidByMemberId ?? e.memberId) == data.scopeMemberId
                              : e.memberId == data.scopeMemberId));
                  return [
                    formatDayHeader(e.date),
                    description(e),
                    isExpense ? formatMoney(e.amountCents) : '',
                    isIncome ? formatMoney(e.amountCents) : '',
                    formatMoney(row.balanceCents),
                  ];
                }(),
            ],
          ),
        ],
      ),
    );

    return doc.save();
  }

  pw.Widget _summaryRow(String label, String value, pw.TextStyle Function({double size, bool isBold, PdfColor? color}) style,
      {bool bold = false, PdfColor? valueColor}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label, style: style(size: 9, isBold: bold)),
          pw.Text(value, style: style(size: 9, isBold: bold, color: valueColor)),
        ],
      ),
    );
  }
}
