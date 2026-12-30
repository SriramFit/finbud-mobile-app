import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:finbud/cloud/cloud_config.dart';
import 'package:finbud/cloud/cloud_sync.dart';
import 'package:finbud/data/category_store.dart';
import 'package:finbud/data/memory_ledger_store.dart';
import 'package:finbud/services/budget_service.dart';
import 'package:finbud/services/recurring_service.dart';
import 'package:finbud/state/app_state.dart';

import 'support/fake_cloud_backend.dart';

const _config = CloudConfig(
  url: 'https://abcd.supabase.co',
  key: 'sb_publishable_1234567890abcdef',
);

int _deviceCounter = 0;

Future<AppState> _deviceState(FakeCloudBackend backend) async {
  final id = ++_deviceCounter;
  final cloud = CloudSync(
    configStore: MemoryCloudConfigStore(_config),
    backendFactory: (_) async => backend,
  );
  await cloud.restore();
  final state = AppState(
    MemoryLedgerStore(),
    cloud: cloud,
    categoryStore: CategoryStore(prefix: 'device${id}_'),
    budgetService: BudgetService(store: MemoryBudgetStore()),
    recurringService: RecurringService(store: MemoryRecurringStore()),
  );
  await state.load();
  return state;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('custom categories sync between devices sharing a household', () async {
    SharedPreferences.setMockInitialValues({});
    final backend = FakeCloudBackend()
      ..seedSession()
      ..seedHousehold();

    final deviceA = await _deviceState(backend);
    final deviceB = await _deviceState(backend);

    final added = await deviceA.addCustomCategory(
      'Decoration',
      income: false,
      cardPayment: false,
    );
    expect(added, isTrue);
    expect(backend.categoryRows, contains('expense|Decoration'));

    await deviceB.refreshFromCloud();
    expect(
      deviceB.categoriesFor(income: false, cardPayment: false),
      contains('Decoration'),
    );
    expect(deviceB.customExpenseCategories, contains('Decoration'));

    await deviceB.removeCustomCategory(
      'Decoration',
      income: false,
      cardPayment: false,
    );
    expect(backend.categoryRows, isNot(contains('expense|Decoration')));

    await deviceA.refreshFromCloud();
    expect(
      deviceA.categoriesFor(income: false, cardPayment: false),
      isNot(contains('Decoration')),
    );

    backend.failWrites = true;
    final offlineAdded = await deviceB.addCustomCategory(
      'Gardening',
      income: false,
      cardPayment: false,
    );
    expect(offlineAdded, isTrue);
    expect(
      deviceB.categoriesFor(income: false, cardPayment: false),
      contains('Gardening'),
    );
    expect(backend.categoryRows, isNot(contains('expense|Gardening')));

    backend.failWrites = false;
    await deviceB.refreshFromCloud();
    expect(backend.categoryRows, contains('expense|Gardening'));

    await deviceA.refreshFromCloud();
    expect(
      deviceA.categoriesFor(income: false, cardPayment: false),
      contains('Gardening'),
    );

    // Income categories sync by kind, not into expenses.
    final addedIncome = await deviceA.addCustomCategory(
      'Freelance',
      income: true,
      cardPayment: false,
    );
    expect(addedIncome, isTrue);

    await deviceB.refreshFromCloud();
    expect(
      deviceB.categoriesFor(income: true, cardPayment: false),
      contains('Freelance'),
    );
    expect(
      deviceB.categoriesFor(income: false, cardPayment: false),
      isNot(contains('Freelance')),
    );
    expect(backend.categoryRows, contains('income|Freelance'));

    deviceA.cloud?.dispose();
    deviceB.cloud?.dispose();
    deviceA.dispose();
    deviceB.dispose();
  });
}
