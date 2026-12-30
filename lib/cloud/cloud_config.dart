import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The Supabase project this install talks to. Both values are safe to share:
/// the URL and the anon/publishable key are designed to be used in client apps,
/// and row-level security protects the actual data.
class CloudConfig {
  const CloudConfig({required this.url, required this.key});

  final String url;
  final String key;

  /// Short, friendly name for the project, e.g. `abcd.supabase.co`.
  String get host {
    final parsed = Uri.tryParse(url);
    return parsed?.host.isNotEmpty == true ? parsed!.host : url;
  }

  String get normalizedUrl {
    var value = url.trim();
    while (value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    return value;
  }

  static String? validateUrl(String value) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      return 'Enter the full project URL, e.g. https://abcd.supabase.co';
    }
    if (uri.scheme != 'https' && uri.scheme != 'http') {
      return 'The URL must start with https://';
    }
    return null;
  }

  static String? validateKey(String value) {
    final key = value.trim();
    if (key.isEmpty) return 'Paste the anon / publishable key.';
    if (key.length < 20) return 'That key looks too short to be valid.';
    return null;
  }

  static String? validate({required String url, required String key}) =>
      validateUrl(url) ?? validateKey(key);
}

/// Persists the project connection between launches.
abstract class CloudConfigStore {
  Future<CloudConfig?> read();

  Future<void> write(CloudConfig config);

  Future<void> clear();
}

class PrefsCloudConfigStore implements CloudConfigStore {
  static const _urlKey = 'cloud.supabase.url';
  static const _keyKey = 'cloud.supabase.key';
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  @override
  Future<CloudConfig?> read() async {
    try {
      final url = await _storage.read(key: _urlKey);
      final key = await _storage.read(key: _keyKey);
      if (url != null && key != null && url.isNotEmpty && key.isNotEmpty) {
        return CloudConfig(url: url, key: key);
      }
    } catch (_) {
      // Fall back to legacy prefs below.
    }

    // Migrate legacy plain-prefs config (if any) into secure storage.
    final prefs = await SharedPreferences.getInstance();
    final url = prefs.getString(_urlKey);
    final key = prefs.getString(_keyKey);
    if (url == null || key == null || url.isEmpty || key.isEmpty) return null;
    final config = CloudConfig(url: url, key: key);
    try {
      await _storage.write(key: _urlKey, value: config.normalizedUrl);
      await _storage.write(key: _keyKey, value: config.key.trim());
      await prefs.remove(_urlKey);
      await prefs.remove(_keyKey);
    } catch (_) {
      // Keep prefs as fallback if secure storage unavailable.
    }
    return config;
  }

  @override
  Future<void> write(CloudConfig config) async {
    try {
      await _storage.write(key: _urlKey, value: config.normalizedUrl);
      await _storage.write(key: _keyKey, value: config.key.trim());
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_urlKey);
      await prefs.remove(_keyKey);
      return;
    } catch (e) {
      // In release, do not silently persist sensitive config in plaintext.
      if (!kDebugMode) rethrow;
      debugPrint(
        '[config] secure storage write failed, using debug fallback: $e',
      );
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_urlKey, config.normalizedUrl);
    await prefs.setString(_keyKey, config.key.trim());
  }

  @override
  Future<void> clear() async {
    try {
      await _storage.delete(key: _urlKey);
      await _storage.delete(key: _keyKey);
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_urlKey);
    await prefs.remove(_keyKey);
  }
}

/// In-memory store used by tests.
class MemoryCloudConfigStore implements CloudConfigStore {
  MemoryCloudConfigStore([this._config]);

  CloudConfig? _config;

  @override
  Future<CloudConfig?> read() async => _config;

  @override
  Future<void> write(CloudConfig config) async => _config = config;

  @override
  Future<void> clear() async => _config = null;
}
