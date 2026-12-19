import 'package:path/path.dart' as p;
import 'package:sqflite_sqlcipher/sqflite.dart';

import '../../config/app_constants.dart';
import '../../core/security/crypto_key_service.dart';

class LocalDatabaseManager {
  final CryptoKeyService _cryptoKeyService;

  Database? _db;
  String? _activeUserId;

  LocalDatabaseManager(this._cryptoKeyService);

  bool get isOpen => _db != null && _db!.isOpen;
  String? get activeUserId => _activeUserId;

  Database get database {
    final db = _db;
    if (db == null || !db.isOpen) {
      throw StateError('Encrypted local database is not open.');
    }
    return db;
  }

  Future<Database> openForUser(String userId) async {
    if (_db != null && _db!.isOpen && _activeUserId == userId) {
      return _db!;
    }
    await close();

    final dbDir = await getDatabasesPath();
    final safeUserId = userId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final dbPath = p.join(dbDir, 'inout_$safeUserId.db');
    final encryptionKey =
        await _cryptoKeyService.getOrCreateDatabaseKey(userId);

    final opened = await openDatabase(
      dbPath,
      password: encryptionKey,
      version: AppConstants.localDbSchemaVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON;');
        await db.rawQuery('PRAGMA journal_mode = WAL;');
      },
      onCreate: (db, version) async {
        await createSchemaV1(db);
        await createSchemaV2(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        await db.transaction((txn) async {
          await runMigrations(txn, oldVersion, newVersion);
        });
      },
    );

    _db = opened;
    _activeUserId = userId;
    return opened;
  }

  Future<void> close() async {
    if (_db != null && _db!.isOpen) {
      await _db!.close();
    }
    _db = null;
    _activeUserId = null;
  }

  static Future<void> createSchemaV1(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS profiles (
        id TEXT PRIMARY KEY NOT NULL,
        full_name TEXT NOT NULL,
        email TEXT NOT NULL,
        initials TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        sync_status TEXT NOT NULL DEFAULT 'synced' CHECK (sync_status IN ('pending','synced','failed')),
        version INTEGER NOT NULL DEFAULT 1
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS user_settings (
        user_id TEXT PRIMARY KEY NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
        currency TEXT NOT NULL DEFAULT 'PHP (₱)',
        notifications_enabled INTEGER NOT NULL DEFAULT 1 CHECK (notifications_enabled IN (0, 1)),
        dark_mode INTEGER NOT NULL DEFAULT 0 CHECK (dark_mode IN (0, 1)),
        hide_balance INTEGER NOT NULL DEFAULT 0 CHECK (hide_balance IN (0, 1)),
        updated_at TEXT NOT NULL,
        sync_status TEXT NOT NULL DEFAULT 'synced' CHECK (sync_status IN ('pending','synced','failed')),
        version INTEGER NOT NULL DEFAULT 1
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS wallets (
        id TEXT PRIMARY KEY NOT NULL,
        user_id TEXT NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
        name TEXT NOT NULL,
        short_name TEXT NOT NULL,
        account_mask TEXT NOT NULL,
        type_label TEXT NOT NULL,
        compact_type_label TEXT NOT NULL,
        theme TEXT NOT NULL CHECK (theme IN (
          'gcash','maya','bdo','bpi','cash','unionbank','seabank','gotyme','custom'
        )),
        balance_centavos INTEGER NOT NULL DEFAULT 0,
        total_received_centavos INTEGER NOT NULL DEFAULT 0 CHECK (total_received_centavos >= 0),
        total_spent_centavos INTEGER NOT NULL DEFAULT 0 CHECK (total_spent_centavos >= 0),
        sort_order INTEGER NOT NULL DEFAULT 100,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        deleted_at TEXT,
        sync_status TEXT NOT NULL DEFAULT 'pending' CHECK (sync_status IN ('pending','synced','failed')),
        version INTEGER NOT NULL DEFAULT 1
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS categories (
        id TEXT PRIMARY KEY NOT NULL,
        user_id TEXT NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
        name TEXT NOT NULL,
        kind TEXT NOT NULL CHECK (kind IN ('expense','income','transfer')),
        icon_key TEXT NOT NULL,
        is_system INTEGER NOT NULL DEFAULT 0 CHECK (is_system IN (0, 1)),
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        deleted_at TEXT,
        sync_status TEXT NOT NULL DEFAULT 'pending' CHECK (sync_status IN ('pending','synced','failed')),
        version INTEGER NOT NULL DEFAULT 1
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS budgets (
        id TEXT PRIMARY KEY NOT NULL,
        user_id TEXT NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
        category_id TEXT NOT NULL REFERENCES categories(id) ON DELETE CASCADE,
        period_month TEXT NOT NULL,
        limit_centavos INTEGER NOT NULL CHECK (limit_centavos >= 50000),
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        deleted_at TEXT,
        sync_status TEXT NOT NULL DEFAULT 'pending' CHECK (sync_status IN ('pending','synced','failed')),
        version INTEGER NOT NULL DEFAULT 1,
        UNIQUE (user_id, category_id, period_month)
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS transactions (
        id TEXT PRIMARY KEY NOT NULL,
        user_id TEXT NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
        wallet_id TEXT NOT NULL REFERENCES wallets(id) ON DELETE RESTRICT,
        category_id TEXT NOT NULL REFERENCES categories(id) ON DELETE RESTRICT,
        title TEXT NOT NULL,
        amount_centavos INTEGER NOT NULL CHECK (amount_centavos > 0),
        type TEXT NOT NULL CHECK (type IN ('expense','income')),
        tx_date TEXT NOT NULL,
        time_label TEXT NOT NULL,
        occurred_at TEXT NOT NULL,
        notes TEXT,
        transfer_group_id TEXT,
        is_seed INTEGER NOT NULL DEFAULT 0 CHECK (is_seed IN (0, 1)),
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        deleted_at TEXT,
        sync_status TEXT NOT NULL DEFAULT 'pending' CHECK (sync_status IN ('pending','synced','failed')),
        version INTEGER NOT NULL DEFAULT 1
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_queue (
        id TEXT PRIMARY KEY NOT NULL,
        entity_type TEXT NOT NULL CHECK (entity_type IN (
          'profile','user_settings','wallet','category','budget','transaction','transfer_pair'
        )),
        entity_id TEXT NOT NULL,
        operation TEXT NOT NULL CHECK (operation IN ('UPSERT','DELETE','TRANSFER')),
        payload_json TEXT NOT NULL,
        base_version INTEGER NOT NULL DEFAULT 1,
        retry_count INTEGER NOT NULL DEFAULT 0,
        next_retry_at TEXT,
        last_error TEXT,
        status TEXT NOT NULL DEFAULT 'queued' CHECK (status IN ('queued','in_flight','failed_permanent')),
        created_at TEXT NOT NULL
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_metadata (
        key TEXT PRIMARY KEY NOT NULL,
        value TEXT NOT NULL,
        updated_at TEXT NOT NULL
      );
    ''');

    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_wallets_user_active ON wallets(user_id, deleted_at, sort_order);',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_categories_user_active ON categories(user_id, deleted_at, kind);',
    );
    await db.execute(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_categories_unique_name ON categories(user_id, lower(name)) WHERE deleted_at IS NULL;',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_tx_user_date ON transactions(user_id, deleted_at, tx_date DESC, occurred_at DESC);',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_tx_wallet ON transactions(wallet_id, deleted_at, tx_date DESC);',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_tx_category ON transactions(category_id, deleted_at, tx_date DESC);',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_tx_transfer_group ON transactions(transfer_group_id) WHERE transfer_group_id IS NOT NULL;',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_budgets_month ON budgets(user_id, period_month, deleted_at);',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_sync_queue_dispatch ON sync_queue(status, next_retry_at, created_at);',
    );
  }

  static Future<void> runMigrations(
    DatabaseExecutor txn,
    int oldVersion,
    int newVersion,
  ) async {
    // Forward-only schema upgrades for future versions (e.g. if (oldVersion < 2) ...)
    if (oldVersion < 1) {
      await createSchemaV1(txn);
    }
    if (oldVersion < 2) {
      await createSchemaV2(txn);
    }
  }

  static Future<void> createSchemaV2(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_conflicts (
        client_mutation_id TEXT PRIMARY KEY NOT NULL
          REFERENCES sync_queue(id) ON DELETE CASCADE,
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        local_payload_json TEXT NOT NULL,
        remote_payload_json TEXT NOT NULL,
        remote_version INTEGER NOT NULL,
        created_at TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'open' CHECK (status IN ('open','resolved'))
      );
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_sync_conflicts_entity '
      'ON sync_conflicts(entity_type, entity_id, status);',
    );
  }
}
