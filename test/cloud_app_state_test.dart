import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:finbud/cloud/cloud_config.dart';
import 'package:finbud/cloud/cloud_sync.dart';
import 'package:finbud/data/memory_ledger_store.dart';
import 'package:finbud/models/ledger_entry.dart';
import 'package:finbud/models/member.dart';
import 'package:finbud/services/budget_service.dart';
import 'package:finbud/services/recurring_service.dart';
import 'package:finbud/state/app_state.dart';

import 'support/fake_cloud_backend.dart';

const _config = CloudConfig(
  url: 'https://abcd.supabase.co',
  key: 'sb_publishable_1234567890abcdef',
);

Member _remoteMember() => Member(
  id: 'member-9',
  name: 'Guest',
  colorValue: 0xFF12855C,
  openingDate: DateTime(2026, 11, 1),
  sortOrder: 3,
);

LedgerEntry _remoteEntry() => LedgerEntry(
  id: 'remote-1',
  memberId: 'member-9',
  date: DateTime(2026, 11, 7),
  particulars: 'Train pass',
  type: EntryType.expense,
  account: LedgerAccount.card,
  amountCents: 12000,
  category: 'Transport',
  createdAt: DateTime(2026, 11, 7, 9),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});
  test(
    'local writes are pushed and a pull replaces the local ledger',
    () async {
      final backend = FakeCloudBackend()
        ..seedSession()
        ..seedHousehold();
      final cloud = CloudSync(
        configStore: MemoryCloudConfigStore(_config),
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
      if (state.members.isEmpty) {
        await state.addMember(
          name: 'Priya',
          colorValue: 0xFF7C5CE0,
          openingDate: DateTime(2026, 11, 1),
        );
      }
      expect(state.members, isNotEmpty);

      // Saving a member and an entry reaches the shared household.
      final member = state.members.first;
      await state.saveMember(member);
      expect(backend.memberMap, contains(member.id));

      final entry = LedgerEntry(
        id: 'local-1',
        memberId: member.id,
        date: DateTime(2026, 11, 6),
        particulars: 'Hydro bill',
        type: EntryType.expense,
        account: LedgerAccount.bank,
        amountCents: 9800,
        category: 'Utilities',
        createdAt: DateTime(2026, 11, 6, 8),
      );
      await state.saveEntry(entry);
      expect(backend.entryMap, contains('local-1'));

      // Another phone adds a person and an entry; a pull brings them in.
      backend.memberMap['member-9'] = _remoteMember();
      backend.entryMap['remote-1'] = _remoteEntry();
      await state.refreshFromCloud();

      expect(state.members.map((item) => item.id), contains('member-9'));
      expect(state.entries.map((item) => item.id), contains('remote-1'));
      expect(state.entries.map((item) => item.id), contains('local-1'));
    },
  );

  test('deleting an entry removes it from the household too', () async {
    final backend = FakeCloudBackend()
      ..seedSession()
      ..seedHousehold();
    final cloud = CloudSync(
      configStore: MemoryCloudConfigStore(_config),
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
    if (state.members.isEmpty) {
      await state.addMember(
        name: 'Priya',
        colorValue: 0xFF7C5CE0,
        openingDate: DateTime(2026, 11, 1),
      );
    }
    final entry = LedgerEntry(
      id: 'to-delete',
      memberId: state.members.first.id,
      date: DateTime(2026, 11, 6),
      particulars: 'Temporary',
      type: EntryType.expense,
      account: LedgerAccount.bank,
      amountCents: 500,
      category: 'Other',
      note: 'test',
      createdAt: DateTime(2026, 11, 6, 8),
    );
    await state.saveEntry(entry);
    expect(backend.entryMap, contains('to-delete'));

    await state.deleteEntry('to-delete');

    expect(backend.entryMap, isNot(contains('to-delete')));
    expect(state.entries, isEmpty);
  });

  test(
    "an empty household adopts this phone's ledger instead of wiping it",
    () async {
      final backend = FakeCloudBackend()
        ..seedSession()
        ..seedHousehold();
      final cloud = CloudSync(
        configStore: MemoryCloudConfigStore(_config),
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
      if (state.members.isEmpty) {
        await state.addMember(
          name: 'Priya',
          colorValue: 0xFF7C5CE0,
          openingDate: DateTime(2026, 11, 1),
        );
      }

      // The household exists but has no rows yet (freshly created).
      await state.refreshFromCloud();

      expect(backend.memberMap, isNotEmpty);
      expect(state.members, isNotEmpty);
    },
  );
}
