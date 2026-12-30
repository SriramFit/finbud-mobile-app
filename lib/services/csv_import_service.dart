import 'dart:io';

import '../models/ledger_entry.dart';
import '../models/member.dart';
import '../utils/dates.dart';
import '../utils/money.dart';

class CsvImportRow {
  const CsvImportRow({
    required this.date,
    required this.particulars,
    required this.type,
    required this.account,
    required this.amountCents,
    this.category,
    this.note,
  });

  final DateTime date;
  final String particulars;
  final EntryType type;
  final LedgerAccount account;
  final int amountCents;
  final String? category;
  final String? note;
}

class CsvImportResult {
  const CsvImportResult({required this.imported, required this.duplicates, required this.skipped});
  final List<LedgerEntry> imported;
  final int duplicates;
  final int skipped;
}

class CsvImportService {
  const CsvImportService();

  Future<CsvImportResult> importFromPath({
    required String path,
    required Member member,
    required List<LedgerEntry> existing,
  }) async {
    final text = await File(path.trim()).readAsString();
    return importFromText(text: text, member: member, existing: existing);
  }

  CsvImportResult importFromText({
    required String text,
    required Member member,
    required List<LedgerEntry> existing,
  }) {
    final rows = _parseCsv(text);
    if (rows.isEmpty) return const CsvImportResult(imported: [], duplicates: 0, skipped: 0);
    final header = rows.first.map(_norm).toList();
    final hasHeader = header.any((h) => [
          'date', 'particulars', 'description', 'details', 'amount', 'debit', 'credit', 'type', 'category', 'account', 'note'
        ].contains(h));
    final dataRows = hasHeader ? rows.skip(1) : rows;
    final idx = _indexMap(hasHeader ? header : const []);

    final existingKeys = existing.map(_keyFor).toSet();
    final imported = <LedgerEntry>[];
    var duplicates = 0;
    var skipped = 0;

    for (final row in dataRows) {
      if (row.every((c) => c.trim().isEmpty)) continue;
      final parsed = _rowToEntry(row: row, idx: idx, member: member);
      if (parsed == null) {
        skipped++;
        continue;
      }
      final key = _keyFor(parsed);
      if (existingKeys.contains(key)) {
        duplicates++;
        continue;
      }
      existingKeys.add(key);
      imported.add(parsed);
    }
    return CsvImportResult(imported: imported, duplicates: duplicates, skipped: skipped);
  }

  LedgerEntry? _rowToEntry({required List<String> row, required Map<String, int> idx, required Member member}) {
    String pick(List<String> names, [int? fallback]) {
      for (final n in names) {
        final i = idx[n];
        if (i != null && i < row.length) return row[i].trim();
      }
      if (fallback != null && fallback < row.length) return row[fallback].trim();
      return '';
    }

    final dateRaw = pick(['date', 'transaction date', 'posted date'], 0);
    final particulars = pick(['particulars', 'description', 'details', 'merchant', 'name'], 1);
    if (dateRaw.isEmpty || particulars.isEmpty) return null;
    final date = _parseDate(dateRaw);
    if (date == null) return null;

    final typeRaw = _norm(pick(['type', 'transaction type']));
    final accountRaw = _norm(pick(['account']));
    final category = pick(['category']);
    final note = pick(['note', 'memo']);

    final amountRaw = pick(['amount'], 5);
    final debitRaw = pick(['debit', 'withdrawal', 'spend']);
    final creditRaw = pick(['credit', 'deposit', 'income']);

    int? cents;
    EntryType type = EntryType.expense;
    if (debitRaw.isNotEmpty && _parseAmount(debitRaw) != null) {
      cents = _parseAmount(debitRaw)!.abs();
      type = EntryType.expense;
    } else if (creditRaw.isNotEmpty && _parseAmount(creditRaw) != null) {
      cents = _parseAmount(creditRaw)!.abs();
      type = EntryType.income;
    } else {
      final parsed = _parseAmount(amountRaw);
      if (parsed == null) return null;
      cents = parsed.abs();
      if (typeRaw.contains('income') || typeRaw.contains('deposit') || typeRaw.contains('credit')) {
        type = EntryType.income;
      } else if (typeRaw.contains('card payment') || typeRaw.contains('card bill') || typeRaw.contains('payment')) {
        type = EntryType.cardPayment;
      } else if (parsed < 0) {
        type = EntryType.expense;
      } else {
        type = typeRaw.contains('expense') ? EntryType.expense : (typeRaw.isEmpty ? EntryType.expense : EntryType.income);
      }
    }

    final account = accountRaw.contains('card') || accountRaw.contains('credit')
        ? LedgerAccount.card
        : LedgerAccount.bank;
    final inferredType = typeRaw.contains('card payment') || typeRaw.contains('card bill')
        ? EntryType.cardPayment
        : type;

    if (cents <= 0) return null;
    return LedgerEntry(
      id: 'entry-${DateTime.now().microsecondsSinceEpoch}-${particulars.hashCode}-${cents}',
      memberId: member.id,
      date: date,
      particulars: particulars,
      type: inferredType,
      account: inferredType == EntryType.cardPayment ? LedgerAccount.bank : account,
      amountCents: cents,
      category: category.isEmpty ? null : category,
      note: note.isEmpty ? null : note,
      createdAt: DateTime.now(),
    );
  }

  String _keyFor(LedgerEntry e) => [
        e.memberId,
        formatDateKey(e.date),
        e.amountCents.toString(),
        e.type.name,
        e.account.name,
        e.particulars.trim().toLowerCase(),
      ].join('|');

  int? _parseAmount(String raw) {
    final t = raw.trim();
    if (t.isEmpty) return null;
    var cleaned = t.replaceAll(RegExp(r'[^0-9.,-]'), '');
    if (t.startsWith('(') && t.endsWith(')')) {
      cleaned = '-${cleaned.replaceAll('-', '')}';
    }
    if (cleaned.isEmpty || cleaned == '-') return null;
    return parseMoneyToCents(cleaned.replaceAll(',', '')) ?? parseMoneyToCents(cleaned);
  }

  DateTime? _parseDate(String raw) {
    final t = raw.trim();
    if (t.isEmpty) return null;
    try {
      return parseDateKey(t.length >= 10 ? t.substring(0, 10) : t);
    } catch (_) {}
    final parts = t.split(RegExp(r'[/\-]'));
    if (parts.length == 3) {
      // try MM/DD/YYYY or DD/MM/YYYY
      final a = int.tryParse(parts[0]);
      final b = int.tryParse(parts[1]);
      var c = int.tryParse(parts[2]);
      if (a != null && b != null && c != null) {
        if (c < 100) c += 2000;
        if (a > 12 && b <= 12) return DateTime(c, b, a);
        if (b > 12 && a <= 12) return DateTime(c, a, b);
        // default MM/DD/YYYY
        if (a <= 12 && b <= 31) return DateTime(c, a, b);
      }
    }
    return DateTime.tryParse(t);
  }

  Map<String, int> _indexMap(List<String> header) {
    final map = <String, int>{};
    for (var i = 0; i < header.length; i++) {
      map[header[i]] = i;
    }
    return map;
  }

  String _norm(String s) => s.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  List<List<String>> _parseCsv(String text) {
    final rows = <List<String>>[];
    final row = <String>[];
    final buf = StringBuffer();
    var inQuotes = false;
    var i = 0;
    while (i < text.length) {
      final ch = text[i];
      if (inQuotes) {
        if (ch == '"' && i + 1 < text.length && text[i + 1] == '"') {
          buf.write('"');
          i += 2;
          continue;
        } else if (ch == '"') {
          inQuotes = false;
          i++;
          continue;
        }
        buf.write(ch);
        i++;
        continue;
      }
      if (ch == '"') {
        inQuotes = true;
      } else if (ch == ',') {
        row.add(buf.toString());
        buf.clear();
      } else if (ch == '\n' || ch == '\r') {
        if (ch == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
        row.add(buf.toString());
        buf.clear();
        rows.add(List<String>.from(row));
        row.clear();
      } else {
        buf.write(ch);
      }
      i++;
    }
    if (buf.isNotEmpty || row.isNotEmpty) {
      row.add(buf.toString());
      rows.add(List<String>.from(row));
    }
    return rows;
  }
}
