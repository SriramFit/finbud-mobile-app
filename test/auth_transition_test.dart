import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:finbud/app.dart';
import 'package:finbud/cloud/cloud_config.dart';
import 'package:finbud/cloud/cloud_sync.dart';
import 'package:finbud/data/memory_ledger_store.dart';
import 'package:finbud/services/budget_service.dart';
import 'package:finbud/services/recurring_service.dart';
import 'package:finbud/state/app_state.dart';

import 'support/fake_cloud_backend.dart';

void main() {
  testWidgets('sign-in and sign-out flips do not throw framework assertions', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final backend = FakeCloudBackend();
    backend.seedHousehold();
    final cloud = CloudSync(
      configStore: MemoryCloudConfigStore(
        const CloudConfig(
          url: 'https://example.supabase.co',
          key: 'a-very-long-publishable-key-for-tests',
        ),
      ),
      backendFactory: (_) async => backend,
    );
    await cloud.restore();
    expect(cloud.isConfigured, isTrue);
    expect(cloud.isSignedIn, isFalse);

    final state = AppState(
      MemoryLedgerStore(),
      cloud: cloud,
      budgetService: BudgetService(store: MemoryBudgetStore()),
      recurringService: RecurringService(store: MemoryRecurringStore()),
    );
    await state.load();

    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      FamilyAccountsApp(state: state, enableAppLock: false),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Sign in to your shared household'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('login-email')),
      'user@example.com',
    );
    await tester.enterText(
      find.byKey(const Key('login-password')),
      'password123',
    );
    await tester.tap(find.text('Sign in'));
    // Bounded pumps only: signing in starts cloud polling timers, so
    // pumpAndSettle() may never settle.
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(
      tester.takeException(),
      isNull,
      reason: 'no framework assertion on sign-in flip',
    );
    expect(find.text('Sign in to your shared household'), findsNothing);
    if (find.text('Quick setup').evaluate().isNotEmpty) {
      await tester.tap(find.text('Skip for now'));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }
    expect(find.text('FinBud'), findsWidgets);

    // Reverse flip: shell -> login on sign-out.
    await cloud.signOut();
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(
      tester.takeException(),
      isNull,
      reason: 'no framework assertion on sign-out flip',
    );
    expect(find.text('Sign in to your shared household'), findsOneWidget);

    // Stop periodic polling timers so the test zone is clean at teardown.
    cloud.dispose();
    state.dispose();
  });
}
