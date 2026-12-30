import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

class AppLockService {
  AppLockService();

  static const _enabledKey = 'security.app_lock_enabled';
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );
  final LocalAuthentication _auth = LocalAuthentication();

  bool get _isWidgetTest =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  Future<bool> isEnabled() async {
    if (_isWidgetTest) return false;
    try {
      return (await _storage.read(key: _enabledKey)) == 'true';
    } catch (_) {
      return false;
    }
  }

  Future<void> setEnabled(bool value) async {
    if (_isWidgetTest) return;
    await _storage.write(key: _enabledKey, value: value ? 'true' : 'false');
  }

  Future<bool> canAuthenticate() async {
    if (kIsWeb || _isWidgetTest) return false;
    try {
      final supported = await _auth.isDeviceSupported();
      final canCheck = await _auth.canCheckBiometrics;
      return supported || canCheck;
    } catch (_) {
      return false;
    }
  }

  Future<bool> authenticate() async {
    try {
      return await _auth.authenticate(
        localizedReason: 'Unlock FinBud to view your ledger',
      );
    } catch (e) {
      debugPrint('[app-lock] auth failed: $e');
      return false;
    }
  }
}
