import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

class BackupService {
  const BackupService();

  static const formatVersion = 1;

  Future<String> exportJson(Map<String, Object?> payload) async {
    final dir = await _targetDir();
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final stamp = DateTime.now();
    final fileName =
        'FinBud-backup-${stamp.year}${stamp.month.toString().padLeft(2, '0')}${stamp.day.toString().padLeft(2, '0')}-'
        '${stamp.hour.toString().padLeft(2, '0')}${stamp.minute.toString().padLeft(2, '0')}${stamp.second.toString().padLeft(2, '0')}.json';
    final file = File(p.join(dir.path, fileName));
    final jsonText = const JsonEncoder.withIndent('  ').convert({
      'format': 'finbud-backup',
      'version': formatVersion,
      'exportedAt': stamp.toIso8601String(),
      ...payload,
    });
    await file.writeAsString(jsonText);
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      await Share.shareXFiles([XFile(file.path)], text: 'FinBud backup');
    }
    return file.path;
  }

  Future<Map<String, Object?>> readJsonFile(String path) async {
    final file = File(path.trim());
    final text = await file.readAsString();
    final decoded = jsonDecode(text);
    if (decoded is! Map) {
      throw const FormatException('Backup file is not a JSON object.');
    }
    return decoded.cast<String, Object?>();
  }

  Map<String, Object?> decodeJson(String text) {
    final decoded = jsonDecode(text);
    if (decoded is! Map) {
      throw const FormatException('Backup data is not a JSON object.');
    }
    return decoded.cast<String, Object?>();
  }

  Future<Directory> _targetDir() async {
    if (!kIsWeb && Platform.isAndroid) {
      return await getDownloadsDirectory() ??
          await getExternalStorageDirectory() ??
          await getApplicationDocumentsDirectory();
    }
    return await getApplicationDocumentsDirectory();
  }
}
