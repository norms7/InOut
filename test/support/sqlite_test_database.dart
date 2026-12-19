import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite_sqlcipher/sqflite.dart' as cipher;

import 'package:inout_finance/core/security/crypto_key_service.dart';
import 'package:inout_finance/core/security/secure_storage_service.dart';
import 'package:inout_finance/data_sources/local/local_database_manager.dart';

class SqliteTestDatabase {
  static Future<Database> open(String path) async {
    sqfliteFfiInit();
    return databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 2,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON;');
        },
        onCreate: (db, version) async {
          await LocalDatabaseManager.createSchemaV1(db);
          await LocalDatabaseManager.createSchemaV2(db);
        },
      ),
    );
  }

  static Future<void> seedUser(DatabaseExecutor db, String userId) async {
    await db.insert('profiles', {
      'id': userId,
      'full_name': 'Test User',
      'email': '$userId@example.test',
      'initials': 'TU',
      'created_at': '2026-01-01T00:00:00Z',
      'updated_at': '2026-01-01T00:00:00Z',
    });
  }

  static Future<void> seedWallet(
    DatabaseExecutor db, {
    required String walletId,
    required String userId,
    required int balanceCentavos,
    int totalReceivedCentavos = 0,
    int totalSpentCentavos = 0,
  }) async {
    await db.insert('wallets', {
      'id': walletId,
      'user_id': userId,
      'name': walletId,
      'short_name': walletId,
      'account_mask': 'Test account',
      'type_label': 'Cash',
      'compact_type_label': 'Cash',
      'theme': 'cash',
      'balance_centavos': balanceCentavos,
      'total_received_centavos': totalReceivedCentavos,
      'total_spent_centavos': totalSpentCentavos,
      'sort_order': 0,
      'created_at': '2026-01-01T00:00:00Z',
      'updated_at': '2026-01-01T00:00:00Z',
    });
  }
}

class TestLocalDatabaseManager extends LocalDatabaseManager {
  TestLocalDatabaseManager(this.testDatabase)
      : super(
          CryptoKeyService(
            SecureStorageService(store: InMemorySecureKeyValueStore()),
          ),
        );

  final cipher.Database testDatabase;

  @override
  bool get isOpen => testDatabase.isOpen;

  @override
  String? get activeUserId => 'user-a';

  @override
  cipher.Database get database => testDatabase;
}
