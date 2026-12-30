import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:finbud/data/app_database.dart';

/// Version 1 had no separate "card spend" idea: every card line was written as
/// a card payment. The upgrade must turn the uncategorised merchant rows back
/// into card spending without touching real bill payments.
void main() {
  late Directory tempDirectory;
  late String databasePath;

  Future<void> addEntry(
    Database db, {
    required String id,
    required String particulars,
    required String type,
    required String account,
    String? category,
  }) {
    return db.insert('entries', {
      'id': id,
      'member_id': 'member-1',
      'date': '2026-11-01',
      'particulars': particulars,
      'type': type,
      'account': account,
      'amount_cents': 1000,
      'category': category,
      'note': null,
      'created_at': '2026-11-01T10:00:00.000',
    });
  }

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    tempDirectory = await Directory.systemTemp.createTemp(
      'family_accounts_migration',
    );
    databasePath = '${tempDirectory.path}/family_accounts.db';
  });

  tearDown(() async {
    await databaseFactory.deleteDatabase(databasePath);
    if (await tempDirectory.exists()) {
      await tempDirectory.delete(recursive: true);
    }
  });

  test('upgrade turns old card purchases into card spending', () async {
    final old = await databaseFactory.openDatabase(
      databasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: AppDatabase.createSchema,
      ),
    );

    await old.insert('members', {
      'id': 'member-1',
      'name': 'Sri',
      'color': 0xFF0E7A63,
      'opening_bank_cents': 0,
      'opening_card_cents': 0,
      'opening_date': '2026-11-01',
      'sort_order': 0,
      'archived': 0,
    });
    await addEntry(
      old,
      id: 'purchase',
      particulars: 'Walmart',
      type: 'cardPayment',
      account: 'bank',
    );
    await addEntry(
      old,
      id: 'visa-payment',
      particulars: 'Visa payment',
      type: 'cardPayment',
      account: 'bank',
    );
    await addEntry(
      old,
      id: 'tagged-payment',
      particulars: 'Costco',
      type: 'cardPayment',
      account: 'bank',
      category: 'Card payment',
    );
    await addEntry(
      old,
      id: 'card-bill',
      particulars: 'Cr Bill up to Dec',
      type: 'cardPayment',
      account: 'bank',
    );
    await addEntry(
      old,
      id: 'rent',
      particulars: 'Rent',
      type: 'expense',
      account: 'bank',
      category: 'Rent',
    );
    await old.close();

    final db = await AppDatabase.openAt(databasePath);
    addTearDown(db.close);

    expect(await db.getVersion(), AppDatabase.schemaVersion);
    final rows = await db.query('entries');
    final byId = {for (final row in rows) row['id'] as String: row};

    expect(byId['purchase']!['type'], 'expense');
    expect(byId['purchase']!['account'], 'card');

    for (final id in ['visa-payment', 'tagged-payment', 'card-bill']) {
      expect(byId[id]!['type'], 'cardPayment', reason: id);
      expect(byId[id]!['account'], 'bank', reason: id);
    }

    expect(byId['rent']!['type'], 'expense');
    expect(byId['rent']!['account'], 'bank');
  });
}
