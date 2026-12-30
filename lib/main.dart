import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'services/notification_service.dart';
import 'services/observability_service.dart';

import 'app.dart';
import 'cloud/cloud_config.dart';
import 'cloud/cloud_sync.dart';
import 'cloud/supabase_backend.dart';
import 'data/app_database.dart';
import 'data/ledger_repository.dart';
import 'state/app_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Observability.instance.initialize();

  if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  final store = PrefsCloudConfigStore();
  // Cloud config is injected per environment (dev/staging/prod) via
  // --dart-define. We never hardcode secrets in source and we never
  // overwrite an already-configured device on startup.
  const envUrl = String.fromEnvironment('SUPABASE_URL');
  const envKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  if (envUrl.isNotEmpty && envKey.isNotEmpty) {
    await store.write(CloudConfig(url: envUrl, key: envKey));
  }

  final cloud = CloudSync(
    configStore: store,
    backendFactory: SupabaseBackend.create,
  );

  final database = await AppDatabase.instance();
  final state = AppState(LedgerRepository(database), cloud: cloud);

  runApp(FamilyAccountsApp(state: state));

  // Listen for deep links (password reset, etc.)
  final appLinks = AppLinks();
  appLinks.uriLinkStream.listen((uri) {
    debugPrint('Deep link received: $uri');
    // Supabase SDK should auto-detect and process deep links.
  });

  // Also check for initial link (app opened via deep link)
  appLinks.getInitialLink().then((uri) {
    if (uri != null) {
      debugPrint('Initial deep link: $uri');
    }
  });

  // Auth restore + first load happen behind the loading screen so the
  // first frame shows immediately instead of waiting on disk/network.
  unawaited(_startup(cloud, state));
}

Future<void> _startup(CloudSync cloud, AppState state) async {
  try {
    await cloud.restore();
    await state.load();
    await NotificationService.instance.initialize();
    if (cloud.canSync) {
      unawaited(state.refreshFromCloud());
    }
  } catch (error, stack) {
    Observability.instance.recordError(error, stack, reason: 'startup');
  }
}
