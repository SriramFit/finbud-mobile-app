import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:finbud/app.dart';
import 'package:finbud/cloud/cloud_config.dart';
import 'package:finbud/cloud/cloud_sync.dart';
import 'package:finbud/data/memory_ledger_store.dart';
import 'package:finbud/models/ledger_entry.dart';
import 'package:finbud/services/budget_service.dart';
import 'package:finbud/services/recurring_service.dart';
import 'package:finbud/state/app_state.dart';
import 'package:finbud/utils/money.dart';

import 'support/fake_cloud_backend.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});
  Future<AppState> createState({bool withSample = true}) async {
    final state = AppState(
      MemoryLedgerStore(),
      budgetService: BudgetService(store: MemoryBudgetStore()),
      recurringService: RecurringService(store: MemoryRecurringStore()),
    );
    await state.load();
    if (withSample) {
      await state.loadSampleMonth();
    }
    return state;
  }

  Future<void> pumpApp(WidgetTester tester, AppState state) async {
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
  }

  /// The editor is a scrollable sheet: bring the target into view before
  /// tapping so taller forms (four kinds, extra chips) still work.
  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('ledger shows the sample month totals', (tester) async {
    final state = await createState();
    await pumpApp(tester, state);

    expect(find.text('FinBud'), findsOneWidget);
    expect(find.textContaining('8,188.24'), findsWidgets);
    expect(find.text('Money out'), findsOneWidget);
    expect(find.textContaining(r'$2,904.08'), findsWidgets);

    await tester.scrollUntilVisible(
      find.text('House rent'),
      320,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('House rent'), findsOneWidget);
  });

  testWidgets('navigation reaches every tab', (tester) async {
    final state = await createState();
    await pumpApp(tester, state);

    await tester.tap(find.text('Cards'));
    await tester.pumpAndSettle();
    expect(find.text('Credit cards'), findsOneWidget);
    expect(find.textContaining('CARDS SETTLED'), findsOneWidget);

    await tester.tap(find.text('Summary'));
    await tester.pumpAndSettle();
    expect(find.text('Summary'), findsWidgets);
    expect(find.text('Income'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('LAST SIX MONTHS'),
      320,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('LAST SIX MONTHS'), findsOneWidget);

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('PREFERENCES'), findsOneWidget);
    final dataRow = find.widgetWithText(ListTile, 'Backup, import & export');
    await tester.scrollUntilVisible(dataRow, 300, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(dataRow);
    await tester.pumpAndSettle();
    await tester.tap(dataRow, warnIfMissed: false);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Export CSV'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Export CSV'), findsOneWidget);
  });

  testWidgets('an entry can be added from the ledger', (tester) async {
    final state = await createState(withSample: false);
    await state.addMember(
      name: 'Me',
      colorValue: 0xFF7C5CE0,
      openingDate: DateTime.now(),
    );
    await pumpApp(tester, state);

    await tester.tap(find.widgetWithText(FloatingActionButton, 'Add entry'));
    await tester.pumpAndSettle();

    expect(find.text('New entry'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('entry-particulars')),
      'Coffee',
    );
    await tester.enterText(find.byKey(const Key('entry-amount')), '12.50');
    await tester.pumpAndSettle();

    await tapVisible(tester, find.byKey(const Key('category-Groceries')));

    await tester.tap(find.byKey(const Key('entry-save')));
    await tester.pumpAndSettle();

    expect(find.text('Coffee'), findsOneWidget);
    expect(find.textContaining(r'$12.50'), findsWidgets);
    expect(state.entries, hasLength(1));
    expect(state.entries.single.category, 'Groceries');
  });

  testWidgets('an expense needs a category before it is saved', (tester) async {
    final state = await createState(withSample: false);
    await state.addMember(
      name: 'Me',
      colorValue: 0xFF7C5CE0,
      openingDate: DateTime.now(),
    );
    await pumpApp(tester, state);

    await tester.tap(find.widgetWithText(FloatingActionButton, 'Add entry'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('entry-particulars')),
      'Coffee',
    );
    await tester.enterText(find.byKey(const Key('entry-amount')), '4.75');
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('entry-save')));
    await tester.pumpAndSettle();

    expect(find.text('Choose a category for this expense.'), findsOneWidget);
    expect(state.entries, isEmpty);

    await tapVisible(tester, find.byKey(const Key('category-Dining')));
    await tester.tap(find.byKey(const Key('entry-save')));
    await tester.pumpAndSettle();

    expect(state.entries, hasLength(1));
    expect(state.entries.single.category, 'Dining');
  });

  testWidgets('a card spend uses the spending categories and adds to the due', (
    tester,
  ) async {
    final state = await createState(withSample: false);
    await state.addMember(
      name: 'Me',
      colorValue: 0xFF7C5CE0,
      openingDate: DateTime.now(),
    );
    await pumpApp(tester, state);

    await tester.tap(find.widgetWithText(FloatingActionButton, 'Add entry'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('entry-kind-cardSpend')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('category-Groceries')), findsOneWidget);
    expect(find.byKey(const Key('category-Bills')), findsOneWidget);
    expect(find.byKey(const Key('category-Entertainment')), findsOneWidget);
    expect(find.byKey(const Key('category-Vacation')), findsOneWidget);
    expect(find.byKey(const Key('category-Gift')), findsOneWidget);
    expect(find.byKey(const Key('category-Card payment')), findsNothing);

    await tester.enterText(
      find.byKey(const Key('entry-particulars')),
      'Walmart',
    );
    await tester.enterText(find.byKey(const Key('entry-amount')), '40.00');
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('entry-save')));
    await tester.pumpAndSettle();
    expect(find.text('Choose a category for this expense.'), findsOneWidget);
    expect(state.entries, isEmpty);

    await tapVisible(tester, find.byKey(const Key('category-Groceries')));
    await tester.tap(find.byKey(const Key('entry-save')));
    await tester.pumpAndSettle();

    final saved = state.entries.single;
    expect(saved.type, EntryType.expense);
    expect(saved.account, LedgerAccount.card);
    expect(saved.category, 'Groceries');
    expect(state.view.memberById(saved.memberId)!.summary.cardDueCents, 4000);
  });

  testWidgets('choosing Other requires a note', (tester) async {
    final state = await createState(withSample: false);
    await state.addMember(
      name: 'Me',
      colorValue: 0xFF7C5CE0,
      openingDate: DateTime.now(),
    );
    await pumpApp(tester, state);

    await tester.tap(find.widgetWithText(FloatingActionButton, 'Add entry'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('entry-particulars')), 'Misc');
    await tester.enterText(find.byKey(const Key('entry-amount')), '9.99');
    await tester.pumpAndSettle();

    await tapVisible(tester, find.byKey(const Key('category-Other')));
    await tester.tap(find.byKey(const Key('entry-save')));
    await tester.pumpAndSettle();

    expect(find.textContaining('Add a note explaining'), findsOneWidget);
    expect(state.entries, isEmpty);

    await tester.enterText(
      find.byKey(const Key('entry-note')),
      'Cash tip at the market',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('entry-save')));
    await tester.pumpAndSettle();

    expect(state.entries.single.category, 'Other');
    expect(state.entries.single.note, 'Cash tip at the market');
  });

  testWidgets('a card bill can be paid from the bank in one tap', (
    tester,
  ) async {
    final state = await createState();
    await pumpApp(tester, state);

    await tester.tap(find.text('Cards'));
    await tester.pumpAndSettle();

    final priyaBefore = state.view.memberById('member-priya')!;
    expect(priyaBefore.summary.cardDueCents, greaterThan(0));

    await tester.tap(find.byKey(const Key('pay-card-member-priya')));
    await tester.pumpAndSettle();

    expect(find.text('Edit entry'), findsNothing);
    expect(find.textContaining('Use full amount'), findsOneWidget);
    expect(
      find.text(formatMoneyPlain(priyaBefore.summary.cardDueCents)),
      findsOneWidget,
    );
    expect(find.byKey(const Key('category-Card payment')), findsOneWidget);
    expect(find.byKey(const Key('category-Fees')), findsOneWidget);

    await tester.tap(find.byKey(const Key('entry-save')));
    await tester.pumpAndSettle();

    final payment = state.entries.firstWhere(
      (entry) =>
          entry.type == EntryType.cardPayment &&
          entry.memberId == 'member-priya',
    );
    expect(payment.category, 'Card payment');

    final priyaAfter = state.view.memberById('member-priya')!;
    expect(priyaAfter.summary.cardDueCents, 0);
    expect(
      priyaAfter.summary.cardPaymentCents,
      priyaBefore.summary.cardPaymentCents + priyaBefore.summary.cardDueCents,
    );
    expect(priyaAfter.summary.expenseCents, priyaBefore.summary.expenseCents);
  });

  testWidgets('swipe delete asks for confirmation first', (tester) async {
    final state = await createState();
    await pumpApp(tester, state);

    final entry = state.entries.firstWhere(
      (item) => item.particulars == 'Salary for 15 days Nov',
    );

    await tester.scrollUntilVisible(
      find.text('Salary for 15 days Nov'),
      320,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    await tester.drag(
      find.text('Salary for 15 days Nov'),
      const Offset(-500, 0),
    );
    await tester.pumpAndSettle();
    expect(find.text('Delete this entry?'), findsOneWidget);

    await tester.tap(find.text('Keep'));
    await tester.pumpAndSettle();
    expect(find.text('Delete this entry?'), findsNothing);
    expect(state.entries.any((item) => item.id == entry.id), isTrue);

    await tester.drag(
      find.text('Salary for 15 days Nov'),
      const Offset(-500, 0),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(state.entries.any((item) => item.id == entry.id), isFalse);
  });

  testWidgets('member filter narrows the ledger', (tester) async {
    final state = await createState();
    await pumpApp(tester, state);

    await tester.tap(find.text('Priya'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Priya’s account'), findsOneWidget);
    expect(find.text('New Indian Bazaar'), findsNothing);
    expect(state.view.members, hasLength(1));
    expect(
      state.view.allEntries.every((entry) => entry.memberId == 'member-priya'),
      isTrue,
    );
  });

  testWidgets('empty month shows guidance, not broken cards', (tester) async {
    final state = await createState(withSample: false);
    await pumpApp(tester, state);

    expect(find.textContaining('Nothing recorded'), findsOneWidget);

    await tester.tap(find.text('Cards'));
    await tester.pumpAndSettle();
    expect(find.textContaining('CARDS SETTLED'), findsOneWidget);

    await tester.tap(find.text('Summary'));
    await tester.pumpAndSettle();
    expect(find.text('Add income to see your savings rate'), findsOneWidget);
  });

  testWidgets('settings offers shared household setup', (tester) async {
    final cloud = CloudSync(
      configStore: MemoryCloudConfigStore(),
      backendFactory: (_) async => FakeCloudBackend(),
    );
    await cloud.restore();
    final state = AppState(
      MemoryLedgerStore(),
      cloud: cloud,
      budgetService: BudgetService(store: MemoryBudgetStore()),
      recurringService: RecurringService(store: MemoryRecurringStore()),
    );
    await state.load();
    await pumpApp(tester, state);

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    final householdRow = find.widgetWithText(ListTile, 'Shared household');
    await tester.scrollUntilVisible(householdRow, 300, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(householdRow);
    await tester.pumpAndSettle();
    await tester.tap(householdRow, warnIfMissed: false);
    await tester.pumpAndSettle();

    expect(find.text('Shared household'), findsWidgets);
    expect(find.text('Connect Supabase'), findsOneWidget);
  });
}
