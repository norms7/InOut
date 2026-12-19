import 'package:flutter_test/flutter_test.dart';
import 'package:inout_finance/core/security/crypto_key_service.dart';
import 'package:inout_finance/core/security/secure_storage_service.dart';
import 'package:inout_finance/data_sources/local/daos/budget_dao.dart';
import 'package:inout_finance/data_sources/local/daos/category_dao.dart';
import 'package:inout_finance/data_sources/local/daos/profile_dao.dart';
import 'package:inout_finance/data_sources/local/daos/sync_queue_dao.dart';
import 'package:inout_finance/data_sources/local/daos/transaction_dao.dart';
import 'package:inout_finance/data_sources/local/daos/wallet_dao.dart';
import 'package:inout_finance/data_sources/local/local_database_manager.dart';
import 'package:inout_finance/data_sources/remote/auth_remote_api.dart';
import 'package:inout_finance/data_sources/remote/budget_remote_api.dart';
import 'package:inout_finance/data_sources/remote/profile_remote_api.dart';
import 'package:inout_finance/data_sources/remote/sync_remote_api.dart';
import 'package:inout_finance/data_sources/remote/transaction_remote_api.dart';
import 'package:inout_finance/data_sources/remote/wallet_remote_api.dart';
import 'package:inout_finance/services/connectivity_service.dart';
import 'package:inout_finance/sync/sync_engine.dart';

class _FakeDatabaseManager extends LocalDatabaseManager {
  _FakeDatabaseManager(CryptoKeyService cryptoKeyService, this.userId)
      : super(cryptoKeyService);

  final String? userId;

  @override
  bool get isOpen => true;

  @override
  String? get activeUserId => userId;
}

void main() {
  test('refuses to sync when requested user differs from active local DB',
      () async {
    final secureStorage = SecureStorageService(
      store: InMemorySecureKeyValueStore(),
    );
    final dbManager = _FakeDatabaseManager(
      CryptoKeyService(secureStorage),
      'user-a',
    );
    final engine = SyncEngine(
      dbManager: dbManager,
      connectivity: ConnectivityService(),
      authRemoteApi: AuthRemoteApi(),
      profileRemoteApi: ProfileRemoteApi(),
      walletRemoteApi: WalletRemoteApi(),
      transactionRemoteApi: TransactionRemoteApi(),
      budgetRemoteApi: BudgetRemoteApi(),
      syncRemoteApi: SyncRemoteApi(),
      profileDao: ProfileDao(),
      walletDao: WalletDao(),
      categoryDao: CategoryDao(),
      budgetDao: BudgetDao(),
      transactionDao: TransactionDao(),
      syncQueueDao: SyncQueueDao(),
    );

    final result = await engine.syncNow(userId: 'user-b');

    expect(result.errorMessage, contains('active local account'));
    expect(engine.isSyncing, isFalse);
  });

  test('pauses sync while an account transition is in progress', () async {
    final secureStorage = SecureStorageService(
      store: InMemorySecureKeyValueStore(),
    );
    final engine = SyncEngine(
      dbManager: _FakeDatabaseManager(
        CryptoKeyService(secureStorage),
        'user-a',
      ),
      connectivity: ConnectivityService(),
      authRemoteApi: AuthRemoteApi(),
      profileRemoteApi: ProfileRemoteApi(),
      walletRemoteApi: WalletRemoteApi(),
      transactionRemoteApi: TransactionRemoteApi(),
      budgetRemoteApi: BudgetRemoteApi(),
      syncRemoteApi: SyncRemoteApi(),
      profileDao: ProfileDao(),
      walletDao: WalletDao(),
      categoryDao: CategoryDao(),
      budgetDao: BudgetDao(),
      transactionDao: TransactionDao(),
      syncQueueDao: SyncQueueDao(),
    );

    final result = await engine.withAccountTransition(
      () => engine.syncNow(userId: 'user-a'),
    );

    expect(result.errorMessage, contains('account changes'));
    expect(engine.isSyncing, isFalse);
  });
}
