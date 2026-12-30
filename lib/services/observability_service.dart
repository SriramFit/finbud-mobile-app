import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

/// Observability hook.
///
/// - Always captures framework/runtime errors to structured logs.
/// - Forwards to Sentry/GlitchTip when SENTRY_DSN is provided via
///   --dart-define / --dart-define-from-file.
class Observability {
  Observability._();

  static final Observability instance = Observability._();
  static const _dsn = String.fromEnvironment('SENTRY_DSN');

  bool _initialized = false;

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    FlutterError.onError = (details) {
      FlutterError.presentError(details);
      recordFlutterError(details);
    };

    PlatformDispatcher.instance.onError = (error, stack) {
      recordError(error, stack, reason: 'platform.uncaught');
      return true; // handled; prevents silent crash in release.
    };

    if (_dsn.isNotEmpty) {
      try {
        await SentryFlutter.init((options) {
          options.dsn = _dsn;
          options.tracesSampleRate = 0.0;
          options.sendDefaultPii = false;
          options.environment = const String.fromEnvironment(
            'APP_ENV',
            defaultValue: 'dev',
          );
        });
      } catch (e) {
        debugPrint('[obs] Sentry init failed: $e');
      }
    }
  }

  void recordFlutterError(FlutterErrorDetails details) {
    recordError(
      details.exception,
      details.stack ?? StackTrace.current,
      reason: details.context?.toDescription() ?? 'flutter.error',
    );
  }

  void recordError(Object error, StackTrace stack, {String? reason}) {
    debugPrint('[obs] ${reason ?? 'error'}: $error');
    debugPrint('$stack');
    if (_dsn.isNotEmpty) {
      unawaited(
        Sentry.captureException(
          error,
          stackTrace: stack,
          withScope: (scope) {
            if (reason != null) scope.setTag('reason', reason);
          },
        ),
      );
    }
  }
}
