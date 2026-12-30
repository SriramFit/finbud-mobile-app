import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

class UpdateInfo {
  const UpdateInfo({
    required this.versionName,
    required this.versionCode,
    required this.apkUrl,
    this.releaseNotes,
    this.minVersionCode,
  });

  final String versionName;
  final int versionCode;
  final String apkUrl;
  final String? releaseNotes;
  final int? minVersionCode;

  bool isForceFor(int installedVersionCode) {
    final min = minVersionCode;
    return min != null && installedVersionCode < min;
  }

  static UpdateInfo fromJson(Map<String, dynamic> json) {
    String? readString(List<String> keys) {
      for (final key in keys) {
        final value = json[key];
        if (value is String && value.trim().isNotEmpty) return value.trim();
      }
      return null;
    }

    int? readInt(List<String> keys) {
      for (final key in keys) {
        final value = json[key];
        if (value is int) return value;
        if (value is String) return int.tryParse(value.trim());
      }
      return null;
    }

    final versionName = readString(['version_name', 'versionName']);
    final versionCode = readInt(['version_code', 'versionCode']);
    final apkUrl = readString(['apk_url', 'apkUrl']);
    if (versionName == null || versionCode == null || apkUrl == null) {
      throw const FormatException('Invalid update manifest');
    }
    return UpdateInfo(
      versionName: versionName,
      versionCode: versionCode,
      apkUrl: apkUrl,
      releaseNotes: readString(['release_notes', 'releaseNotes']),
      minVersionCode: readInt(['min_version_code', 'minVersionCode']),
    );
  }
}

class UpdateService {
  const UpdateService();

  static const manifestUrl = String.fromEnvironment('UPDATE_MANIFEST_URL');
  static bool get isEnabled => manifestUrl.trim().isNotEmpty;

  /// Compares dotted version names numerically (1.10.0 > 1.9.9).
  static int compareVersions(String a, String b) {
    final pa = a
        .split('.')
        .map((p) => int.tryParse(p.trim()) ?? 0)
        .toList(growable: false);
    final pb = b
        .split('.')
        .map((p) => int.tryParse(p.trim()) ?? 0)
        .toList(growable: false);
    final len = pa.length > pb.length ? pa.length : pb.length;
    for (var i = 0; i < len; i++) {
      final va = i < pa.length ? pa[i] : 0;
      final vb = i < pb.length ? pb[i] : 0;
      if (va != vb) return va.compareTo(vb);
    }
    return 0;
  }

  static bool isNewer({
    required int installedVersionCode,
    required String installedVersionName,
    required UpdateInfo candidate,
  }) {
    if (candidate.versionCode != installedVersionCode) {
      return candidate.versionCode > installedVersionCode;
    }
    return compareVersions(candidate.versionName, installedVersionName) > 0;
  }

  Future<UpdateInfo?> checkForUpdate() async {
    if (!isEnabled) return null;
    try {
      final uri = Uri.tryParse(manifestUrl);
      if (uri == null) return null;
      final client = HttpClient();
      try {
        final request = await client
            .getUrl(uri)
            .timeout(const Duration(seconds: 10));
        final response = await request.close().timeout(
          const Duration(seconds: 10),
        );
        if (response.statusCode != 200) return null;
        final body = await response.transform(utf8.decoder).join();
        final json = jsonDecode(body);
        if (json is! Map<String, dynamic>) return null;
        final info = UpdateInfo.fromJson(json);
        final package = await PackageInfo.fromPlatform();
        final installedCode = int.tryParse(package.buildNumber) ?? 0;
        final newer = isNewer(
          installedVersionCode: installedCode,
          installedVersionName: package.version,
          candidate: info,
        );
        return newer ? info : null;
      } finally {
        client.close(force: true);
      }
    } catch (e) {
      debugPrint('[update] check failed: $e');
      return null;
    }
  }

  // Backward-compatible no-op name (older call sites).
  Future<void> checkForUpdates() async {
    await checkForUpdate();
  }
}
