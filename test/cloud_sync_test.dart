import 'package:flutter_test/flutter_test.dart';

import 'package:finbud/cloud/cloud_config.dart';
import 'package:finbud/cloud/cloud_models.dart';
import 'package:finbud/cloud/cloud_sync.dart';
import 'package:finbud/models/ledger_entry.dart';
import 'package:finbud/models/member.dart';

import 'support/fake_cloud_backend.dart';

const _config = CloudConfig(
  url: 'https://abcd.supabase.co',
  key: 'sb_publishable_1234567890abcdef',
);

Member _member(String id) => Member(
  id: id,
  name: 'Priya',
  colorValue: 0xFF7C5CE0,
  openingDate: DateTime(2026, 11, 1),
);

LedgerEntry _entry(String id, {String memberId = 'member-1'}) => LedgerEntry(
  id: id,
  memberId: memberId,
  date: DateTime(2026, 11, 5),
  particulars: 'Groceries',
  type: EntryType.expense,
  account: LedgerAccount.bank,
  amountCents: 4250,
  category: 'Groceries',
  createdAt: DateTime(2026, 11, 5, 10),
);

Future<
  ({CloudSync cloud, FakeCloudBackend backend, MemoryCloudConfigStore store})
>
createCloud({CloudConfig? saved, FakeCloudBackend? backend}) async {
  final store = MemoryCloudConfigStore(saved);
  final fake = backend ?? FakeCloudBackend();
  final cloud = CloudSync(
    configStore: store,
    backendFactory: (_) async => fake,
  );
  await cloud.restore();
  return (cloud: cloud, backend: fake, store: store);
}

void main() {
  test('configure stores the project and starts signed out', () async {
    final result = await createCloud();
    final cloud = result.cloud;
    final store = result.store;

    expect(cloud.isReady, isTrue);
    expect(cloud.isConfigured, isFalse);

    final ok = await cloud.configure(url: _config.url, key: _config.key);

    expect(ok, isTrue);
    expect(cloud.isConfigured, isTrue);
    expect(cloud.isSignedIn, isFalse);
    expect((await store.read())?.url, _config.url);
    expect(cloud.error, isNull);
  });

  test('invalid project details are rejected before saving', () async {
    final result = await createCloud();
    final cloud = result.cloud;
    final store = result.store;

    final ok = await cloud.configure(url: 'nope', key: 'short');

    expect(ok, isFalse);
    expect(cloud.isConfigured, isFalse);
    expect(await store.read(), isNull);
    expect(cloud.error, isNotNull);
  });

  test('email and password sign-in creates a session', () async {
    final result = await createCloud(saved: _config);
    final cloud = result.cloud;

    expect(await cloud.signUp('priya@gmail.com', 'password123'), isTrue);
    expect(cloud.isSignedIn, isTrue);
    expect(cloud.email, 'priya@gmail.com');

    await cloud.signOut();
    expect(await cloud.signIn('priya@gmail.com', 'password123'), isTrue);
    expect(cloud.isSignedIn, isTrue);
  });

  test('a wrong code leaves the user signed out', () async {
    final result = await createCloud(saved: _config);
    final cloud = result.cloud;

    await cloud.signUp('priya@gmail.com', 'password123');
    await cloud.signOut();
    final ok = await cloud.signIn('priya@gmail.com', 'wrongpass');

    expect(ok, isFalse);
    expect(cloud.isSignedIn, isFalse);
    expect(cloud.error, contains('Invalid'));
  });

  test('creating a household unlocks the ledger and marks the owner', () async {
    final result = await createCloud(saved: _config);
    final cloud = result.cloud;
    await cloud.signUp('priya@gmail.com', 'password123');

    expect(await cloud.createHousehold('Our household'), isTrue);
    expect(cloud.canSync, isTrue);
    expect(cloud.isOwner, isTrue);
    expect(cloud.household?.name, 'Our household');

    final member = _member('member-1');
    final entry = _entry('entry-1');
    expect(
      await cloud.replaceLedger(members: [member], entries: [entry]),
      isTrue,
    );

    final remote = await cloud.downloadLedger();
    expect(remote, isNotNull);
    expect(remote!.members.single.id, 'member-1');
    expect(remote.entries.single.id, 'entry-1');
  });

  test(
    'writes that fail while offline are replayed on the next sync',
    () async {
      final result = await createCloud(saved: _config);
      final cloud = result.cloud;
      final fake = result.backend;
      await cloud.signUp('priya@gmail.com', 'password123');
      await cloud.createHousehold('Our household');

      fake.failWrites = true;
      await cloud.pushEntry(_entry('offline-1'));

      expect(cloud.pendingCount, 1);
      expect(cloud.error, 'Network is down');
      expect(fake.entryMap, isEmpty);

      fake.failWrites = false;
      await cloud.flush();

      expect(cloud.pendingCount, 0);
      expect(fake.entryMap.containsKey('offline-1'), isTrue);
    },
  );

  test('deletes are pushed to the household', () async {
    final result = await createCloud(saved: _config);
    final cloud = result.cloud;
    final fake = result.backend;
    await cloud.signUp('priya@gmail.com', 'password123');
    await cloud.createHousehold('Our household');
    final entry = _entry('entry-1');
    await cloud.pushEntry(entry);
    expect(fake.entryMap, contains('entry-1'));

    await cloud.deleteEntry('entry-1');

    expect(fake.entryMap, isEmpty);
  });

  test('restore brings back a saved project, session and household', () async {
    final fake = FakeCloudBackend()
      ..seedSession()
      ..seedHousehold(name: 'Home');
    final store = MemoryCloudConfigStore(_config);
    final cloud = CloudSync(
      configStore: store,
      backendFactory: (_) async => fake,
    );

    await cloud.restore();

    expect(cloud.isReady, isTrue);
    expect(cloud.isConfigured, isTrue);
    expect(cloud.isSignedIn, isTrue);
    expect(cloud.email, 'user@example.com');
    expect(cloud.household?.name, 'Home');
    expect(cloud.canSync, isTrue);
  });

  test('pending invitations can be found and accepted', () async {
    final fake = FakeCloudBackend()
      ..seedSession()
      ..fakeInvites = [
        const HouseholdInvite(
          id: 'invite-1',
          householdName: 'Shared home',
          invitedByEmail: 'sri@gmail.com',
        ),
      ];
    final cloud = CloudSync(
      configStore: MemoryCloudConfigStore(_config),
      backendFactory: (_) async => fake,
    );
    await cloud.restore();

    expect(cloud.invites.single.id, 'invite-1');

    expect(await cloud.acceptInvite('invite-1'), isTrue);
    expect(cloud.household?.name, 'Shared home');
    expect(cloud.isOwner, isFalse);
    expect(cloud.invites, isEmpty);
  });

  test('invite returns the stored invitation id', () async {
    final result = await createCloud(saved: _config);
    final cloud = result.cloud;
    final fake = result.backend;
    await cloud.signUp('priya@gmail.com', 'password123');
    await cloud.createHousehold('Our household');

    final id = await cloud.invite('sri@gmail.com');

    expect(id, 'invite-new');
    expect(fake.lastInvitedEmail, 'sri@gmail.com');
  });

  test('disconnect clears the project but keeps the session gone', () async {
    final result = await createCloud(saved: _config);
    final cloud = result.cloud;
    final store = result.store;

    await cloud.disconnect();

    expect(cloud.isConfigured, isFalse);
    expect(cloud.isSignedIn, isFalse);
    expect(await store.read(), isNull);
  });

  test('friendlyError unwraps Supabase exception text', () {
    expect(friendlyError(Exception('boom')), 'boom');
    expect(
      friendlyError('AuthException(message: Invalid code, statusCode: 400)'),
      'Invalid code',
    );
  });
}
