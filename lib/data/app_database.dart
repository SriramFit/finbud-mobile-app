import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

/// Opens (and creates on first run) the on-device SQLite database.
class AppDatabase {
  AppDatabase._();

  static const int schemaVersion = 9;

  static Database? _database;

  static Future<Database> instance() async {
    final existing = _database;
    if (existing != null) return existing;

    final directory = await getApplicationSupportDirectory();
    final database = await openAt(p.join(directory.path, 'finbud2.db'));
    _database = database;
    return database;
  }

  /// Opens a database at [path] with the current schema. Tests pass
  /// [inMemoryDatabasePath] here.
  static Future<Database> openAt(String path) {
    return openDatabase(
      path,
      version: schemaVersion,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: createSchema,
      onUpgrade: upgradeSchema,
      onOpen: (db) async {
        // Safety net for devices that missed a migration.
        for (final sql in [
          'ALTER TABLE entries ADD COLUMN receipt_path TEXT',
          'ALTER TABLE entries ADD COLUMN receipt_storage_path TEXT',
        ]) {
          try {
            await db.execute(sql);
          } catch (_) {}
        }
      },
    );
  }

  /// Older versions recorded credit-card purchases as "Card payment" because
  /// the only card action was a payment. Those rows never had a category and
  /// are not bill payments, so turn them back into card spending.
  static Future<void> upgradeSchema(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2) {
      await db.rawUpdate('''
        UPDATE entries
        SET type = 'expense', account = 'card'
        WHERE type = 'cardPayment'
          AND (category IS NULL OR TRIM(category) = '')
          AND LOWER(particulars) NOT LIKE '%payment%'
          AND LOWER(particulars) NOT LIKE '%bill%'
      ''');
    }
    if (oldVersion < 3) {
      try {
        await db.execute('ALTER TABLE members ADD COLUMN email TEXT');
      } catch (_) {
        // Column already exists (idempotent re-run).
      }
    }
    if (oldVersion < 4) {
      try {
        await db.execute(
          'ALTER TABLE entries ADD COLUMN paid_by_member_id TEXT',
        );
      } catch (_) {
        // Column already exists (idempotent re-run).
      }
    }
    if (oldVersion < 5) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS budgets (
          id TEXT PRIMARY KEY,
          member_id TEXT,
          category TEXT NOT NULL,
          monthly_limit_cents INTEGER NOT NULL,
          is_active INTEGER NOT NULL DEFAULT 1,
          updated_at TEXT NOT NULL
        )
      ''');
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_budgets_member ON budgets(member_id)',
      );
    }
    if (oldVersion < 6) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS recurring_rules (
          id TEXT PRIMARY KEY,
          member_id TEXT NOT NULL,
          paid_by_member_id TEXT,
          particulars TEXT NOT NULL,
          type TEXT NOT NULL,
          account TEXT NOT NULL,
          amount_cents INTEGER NOT NULL,
          category TEXT,
          note TEXT,
          frequency TEXT NOT NULL,
          day_of_month INTEGER NOT NULL,
          next_run_date TEXT NOT NULL,
          last_generated_date TEXT,
          is_active INTEGER NOT NULL DEFAULT 1,
          updated_at TEXT NOT NULL
        )
      ''');
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_recurring_next_run ON recurring_rules(next_run_date)',
      );
    }
    if (oldVersion < 7) {
      for (final table in ['budgets', 'recurring_rules']) {
        try {
          await db.execute('ALTER TABLE $table ADD COLUMN deleted_at TEXT');
        } catch (_) {
          // Column already exists (idempotent re-run).
        }
      }
    }
    if (oldVersion < 8) {
      try {
        await db.execute('ALTER TABLE entries ADD COLUMN receipt_path TEXT');
      } catch (_) {
        // Column already exists (idempotent re-run).
      }
    }
    if (oldVersion < 9) {
      try {
        await db.execute('ALTER TABLE entries ADD COLUMN receipt_storage_path TEXT');
      } catch (_) {
        // Column already exists (idempotent re-run).
      }
    }
  }

  static Future<void> createSchema(Database db, int version) async {
    await db.execute('''
      CREATE TABLE members (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        color INTEGER NOT NULL,
        opening_bank_cents INTEGER NOT NULL DEFAULT 0,
        opening_card_cents INTEGER NOT NULL DEFAULT 0,
        opening_date TEXT NOT NULL,
        sort_order INTEGER NOT NULL DEFAULT 0,
        archived INTEGER NOT NULL DEFAULT 0,
        email TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE entries (
        id TEXT PRIMARY KEY,
        member_id TEXT NOT NULL REFERENCES members(id) ON DELETE CASCADE,
        paid_by_member_id TEXT,
        date TEXT NOT NULL,
        particulars TEXT NOT NULL,
        type TEXT NOT NULL,
        account TEXT NOT NULL,
        amount_cents INTEGER NOT NULL,
        category TEXT,
        note TEXT,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX idx_entries_date ON entries(date)');
    await db.execute('CREATE INDEX idx_entries_member ON entries(member_id)');

    await db.execute('''
      CREATE TABLE bill_reminders (
        id TEXT PRIMARY KEY,
        member_id TEXT NOT NULL,
        bill_type TEXT NOT NULL,
        due_day INTEGER NOT NULL,
        amount_cents INTEGER NOT NULL DEFAULT 0,
        is_active INTEGER NOT NULL DEFAULT 1,
        last_paid_date TEXT
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_bill_reminders_member ON bill_reminders(member_id)',
    );

    await db.execute('''
      CREATE TABLE budgets (
        id TEXT PRIMARY KEY,
        member_id TEXT,
        category TEXT NOT NULL,
        monthly_limit_cents INTEGER NOT NULL,
        is_active INTEGER NOT NULL DEFAULT 1,
        updated_at TEXT NOT NULL,
        deleted_at TEXT
      )
    ''');
    await db.execute('CREATE INDEX idx_budgets_member ON budgets(member_id)');

    await db.execute('''
      CREATE TABLE recurring_rules (
        id TEXT PRIMARY KEY,
        member_id TEXT NOT NULL,
        paid_by_member_id TEXT,
        particulars TEXT NOT NULL,
        type TEXT NOT NULL,
        account TEXT NOT NULL,
        amount_cents INTEGER NOT NULL,
        category TEXT,
        note TEXT,
        frequency TEXT NOT NULL,
        day_of_month INTEGER NOT NULL,
        next_run_date TEXT NOT NULL,
        last_generated_date TEXT,
        is_active INTEGER NOT NULL DEFAULT 1,
        updated_at TEXT NOT NULL,
        deleted_at TEXT
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_recurring_next_run ON recurring_rules(next_run_date)',
    );
  }
}
