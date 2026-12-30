import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/ledger_entry.dart';
import '../models/member.dart';
import '../utils/dates.dart';
import '../utils/money.dart';

class ExportService {
  const ExportService();

  /// Writes a CSV of every entry and returns its path.
  Future<String> exportCsv({
    required List<Member> members,
    required List<LedgerEntry> entries,
  }) async {
    final memberNames = {for (final member in members) member.id: member.name};
    final buffer = StringBuffer()
      ..writeln('Date,Member,Particulars,Type,Account,Category,Amount,Note');

    final sorted = [...entries]..sort((a, b) => a.date.compareTo(b.date));
    for (final entry in sorted) {
      buffer.writeln(
        [
          formatDateKey(entry.date),
          _csv(memberNames[entry.memberId] ?? 'Unknown'),
          _csv(entry.particulars),
          entry.type.label,
          entry.account.label,
          _csv(entry.category ?? ''),
          formatMoneyPlain(entry.amountCents),
          _csv(entry.note ?? ''),
        ].join(','),
      );
    }

    Directory directory;
    if (!kIsWeb && Platform.isAndroid) {
      directory =
          await getDownloadsDirectory() ??
          await getExternalStorageDirectory() ??
          await getApplicationDocumentsDirectory();
    } else {
      directory = await getApplicationDocumentsDirectory();
    }

    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    final stamp = DateTime.now();
    final fileName =
        'FinBud-${stamp.year}${stamp.month.toString().padLeft(2, '0')}${stamp.day.toString().padLeft(2, '0')}-'
        '${stamp.hour.toString().padLeft(2, '0')}${stamp.minute.toString().padLeft(2, '0')}.csv';
    final file = File(p.join(directory.path, fileName));
    await file.writeAsString(buffer.toString());
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      await Share.shareXFiles([XFile(file.path)], text: 'FinBud CSV export');
    }
    return file.path;
  }

  String _csv(String value) {
    if (value.contains(',') || value.contains('"') || value.contains('\n')) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }
}
