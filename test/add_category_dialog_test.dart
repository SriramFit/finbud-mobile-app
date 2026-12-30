import 'package:flutter/material.dart';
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

Future<void> _openAddCategoryDialog(WidgetTester tester) async {
  if (find.text('Quick setup').evaluate().isNotEmpty) {
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
  }
  await tester.tap(find.text('Settings'));
  await tester.pumpAndSettle();
  final categoriesRow = find.widgetWithText(ListTile, 'Categories');
  await tester.scrollUntilVisible(
    categoriesRow,
    300,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.ensureVisible(categoriesRow);
  await tester.pumpAndSettle();
  await tester.tap(categoriesRow, warnIfMissed: false);
  await tester.pumpAndSettle();
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(
    find.text('Expense categories'),
    300,
    scrollable: find.byType(Scrollable).first,
  );
  final headerRow = find.ancestor(
    of: find.text('Expense categories'),
    matching: find.byType(Row),
  );
  final addButton = find.descendant(
    of: headerRow.first,
    matching: find.byIcon(Icons.add_circle_outline_rounded),
  );
  await tester.ensureVisible(addButton);
  await tester.pumpAndSettle();
  await tester.tap(addButton);
  await tester.pumpAndSettle();
  expect(find.byType(AlertDialog), findsOneWidget);
}

Future<void> _submitDialog(WidgetTester tester, String name) async {
  await tester.enterText(
    find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    ),
    name,
  );
  await tester.tap(
    find.descendant(of: find.byType(AlertDialog), matching: find.text('Add')),
  );
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  testWidgets(
    'adding a category from settings saves without framework errors',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final state = AppState(
        MemoryLedgerStore(),
        budgetService: BudgetService(store: MemoryBudgetStore()),
        recurringService: RecurringService(store: MemoryRecurringStore()),
      );
      await state.load();
      await state.addMember(
        name: 'Me',
        colorValue: 0xFF7C5CE0,
        openingDate: DateTime.now(),
      );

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

      await _openAddCategoryDialog(tester);
      await _submitDialog(tester, 'Decoration');

      expect(tester.takeException(), isNull);
      expect(
        state.categoriesFor(income: false, cardPayment: false),
        contains('Decoration'),
      );
    },
  );

  testWidgets(
    'adding a category with a connected household and keyboard changes '
    'saves without framework errors',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final backend = FakeCloudBackend()
        ..seedSession()
        ..seedHousehold();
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
        tester.view.viewInsets = FakeViewPadding.zero;
      });

      await tester.pumpWidget(
        FamilyAccountsApp(state: state, enableAppLock: false),
      );
      await tester.pumpAndSettle();

      await _openAddCategoryDialog(tester);

      // Keyboard opens, then dismisses while the dialog exits and the cloud
      // flush / realtime debounce / ledger polling all land.
      tester.view.viewInsets = const FakeViewPadding(bottom: 320);
      await tester.pump(const Duration(milliseconds: 100));

      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'Decoration',
      );
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Add'),
        ),
      );
      for (final bottom in [300.0, 220.0, 120.0, 0.0]) {
        tester.view.viewInsets = FakeViewPadding(bottom: bottom);
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(tester.takeException(), isNull);
      }

      expect(backend.categoryRows, contains('expense|Decoration'));
      expect(
        state.categoriesFor(income: false, cardPayment: false),
        contains('Decoration'),
      );
      cloud.dispose();
      state.dispose();
    },
  );

  testWidgets('adding a category at desktop size saves without errors', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'onboarding_done_user-1': true});
    final state = AppState(
      MemoryLedgerStore(),
      budgetService: BudgetService(store: MemoryBudgetStore()),
      recurringService: RecurringService(store: MemoryRecurringStore()),
    );
    await state.load();
    await state.addMember(
      name: 'Me',
      colorValue: 0xFF7C5CE0,
      openingDate: DateTime.now(),
    );

    // Windows desktop form factor: wide surface, pixel ratio 1, no keyboard.
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      FamilyAccountsApp(state: state, enableAppLock: false),
    );
    await tester.pumpAndSettle();

    await _openAddCategoryDialog(tester);
    await _submitDialog(tester, 'Decoration');

    expect(tester.takeException(), isNull);
    expect(
      state.categoriesFor(income: false, cardPayment: false),
      contains('Decoration'),
    );
    expect(find.text('Decoration'), findsWidgets);
  });
}
