import 'dart:convert';

import 'package:sqflite_sqlcipher/sqflite.dart';

import '../config/app_constants.dart';
import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../core/security/log_sanitizer.dart';
import '../data_sources/local/daos/budget_dao.dart';
import '../data_sources/local/daos/category_dao.dart';
import '../data_sources/local/daos/profile_dao.dart';
import '../data_sources/local/daos/sync_queue_dao.dart';
import '../data_sources/local/daos/transaction_dao.dart';
import '../data_sources/local/daos/wallet_dao.dart';
import '../data_sources/local/local_database_manager.dart';
import '../data_sources/remote/auth_remote_api.dart';
import '../data_sources/remote/budget_remote_api.dart';
import '../data_sources/remote/profile_remote_api.dart';
import '../data_sources/remote/supabase_client_provider.dart';
import '../data_sources/remote/sync_remote_api.dart';
import '../data_sources/remote/transaction_remote_api.dart';
import '../data_sources/remote/wallet_remote_api.dart';
import '../models/sync_mutation_model.dart';
import '../services/connectivity_service.dart';
import 'backoff_policy.dart';
import 'conflict_resolver.dart';

class SyncResult {
  final int pushedCount;
  final int pulledCount;
  final int pendingRemaining;
  final bool skippedOffline;
  final bool requiresReauth;
  final String? errorMessage;

  const SyncResult({
    this.pushedCount = 0,
    this.pulledCount = 0,
    this.pendingRemaining = 0,
    this.skippedOffline = false,
    this.requiresReauth = false,
    this.errorMessage,
  });
}

class SyncEngine {
  static const String _watermarkKey = 'last_synced_at';

  final LocalDatabaseManager _dbManager;
  final ConnectivityService _connectivity;
  final AuthRemoteApi _authRemoteApi;
  final ProfileRemoteApi _profileRemoteApi;
  final WalletRemoteApi _walletRemoteApi;
  final TransactionRemoteApi _transactionRemoteApi;
  final BudgetRemoteApi _budgetRemoteApi;
  final SyncRemoteApi _syncRemoteApi;
  final ProfileDao _profileDao;
  final WalletDao _walletDao;
  final CategoryDao _categoryDao;
  final BudgetDao _budgetDao;
  final TransactionDao _transactionDao;
  final SyncQueueDao _syncQueueDao;
  final ConflictResolver _conflictResolver;
  final BackoffPolicy _backoffPolicy;

  bool _isSyncing = false;

  SyncEngine({
    required LocalDatabaseManager dbManager,
    required ConnectivityService connectivity,
    required AuthRemoteApi authRemoteApi,
    required ProfileRemoteApi profileRemoteApi,
    required WalletRemoteApi walletRemoteApi,
    required TransactionRemoteApi transactionRemoteApi,
    required BudgetRemoteApi budgetRemoteApi,
    required SyncRemoteApi syncRemoteApi,
    required ProfileDao profileDao,
    required WalletDao walletDao,
    required CategoryDao categoryDao,
    required BudgetDao budgetDao,
    required TransactionDao transactionDao,
    required SyncQueueDao syncQueueDao,
    ConflictResolver? conflictResolver,
    BackoffPolicy? backoffPolicy,
  })  : _dbManager = dbManager,
        _connectivity = connectivity,
        _authRemoteApi = authRemoteApi,
        _profileRemoteApi = profileRemoteApi,
        _walletRemoteApi = walletRemoteApi,
        _transactionRemoteApi = transactionRemoteApi,
        _budgetRemoteApi = budgetRemoteApi,
        _syncRemoteApi = syncRemoteApi,
        _profileDao = profileDao,
        _walletDao = walletDao,
        _categoryDao = categoryDao,
        _budgetDao = budgetDao,
        _transactionDao = transactionDao,
        _syncQueueDao = syncQueueDao,
        _conflictResolver = conflictResolver ?? ConflictResolver(),
        _backoffPolicy = backoffPolicy ?? BackoffPolicy();

  bool get isSyncing => _isSyncing;

  Future<int> getPendingCount() async {
    if (!_dbManager.isOpen) return 0;
    return _syncQueueDao.countPending(_dbManager.database);
  }

  Future<String?> getLastSyncedAt() async {
    if (!_dbManager.isOpen) return null;
    return _syncQueueDao.getMetadata(_dbManager.database, _watermarkKey);
  }

  Future<SyncResult> syncNow({
    required String userId,
    bool biometricEnabled = true,
    bool pinEnabled = true,
  }) async {
    if (!SupabaseClientProvider.isInitialized || !_dbManager.isOpen) {
      return const SyncResult(skippedOffline: true);
    }
    if (_isSyncing) {
      final pending = await getPendingCount();
      return SyncResult(pendingRemaining: pending);
    }

    final online = await _connectivity.hasInternetConnection();
    if (!online) {
      final pending = await getPendingCount();
      return SyncResult(skippedOffline: true, pendingRemaining: pending);
    }

    _isSyncing = true;
    var pushed = 0;
    var pulled = 0;

    try {
      final session = _authRemoteApi.currentSession;
      if (session == null || session.isExpired) {
        try {
          await _authRemoteApi.refreshSession();
        } catch (e) {
          final mapped = ErrorMapper.map(e);
          if (mapped is AuthException && mapped.requiresReauth) {
            final pending = await getPendingCount();
            return SyncResult(
              pendingRemaining: pending,
              requiresReauth: true,
              errorMessage: mapped.message,
            );
          }
          rethrow;
        }
      }

      final db = _dbManager.database;

      // 1. Push Phase — Drain outbox in FIFO batches of 50
      while (true) {
        final nowIso = DateTime.now().toUtc().toIso8601String();
        final dueItems = await _syncQueueDao.getDueItems(
          db,
          nowIsoUtc: nowIso,
          limit: AppConstants.syncBatchSize,
        );
        if (dueItems.isEmpty) break;

        final batchPayload = dueItems
            .map((m) => {
                  'client_mutation_id': m.id,
                  'entity_type': SyncMutationModel.entityTypeToSql(m.entityType),
                  'entity_id': m.entityId,
                  'operation': SyncMutationModel.operationToSql(m.operation),
                  'base_version': m.baseVersion,
                  'payload': jsonDecode(m.payloadJson),
                })
            .toList();

        await _syncQueueDao.markInFlight(
          db,
          dueItems.map((e) => e.id).toList(),
        );

        try {
          await _syncRemoteApi.syncBatch(batchPayload);
          await db.transaction((txn) async {
            for (final item in dueItems) {
              await _syncQueueDao.deleteCompleted(txn, item.id);
              await _markLocalEntitySynced(txn, item);
              pushed++;
            }
          });
        } catch (e) {
          final mapped = ErrorMapper.map(e);
          if (mapped is AuthException && mapped.requiresReauth) {
            await db.transaction((txn) async {
              for (final item in dueItems) {
                await _syncQueueDao.scheduleRetry(
                  txn,
                  id: item.id,
                  retryCount: item.retryCount,
                  nextRetryAt: null,
                  lastError: mapped.message,
                );
              }
            });
            final pending = await getPendingCount();
            return SyncResult(
              pushedCount: pushed,
              pendingRemaining: pending,
              requiresReauth: true,
              errorMessage: mapped.message,
            );
          }

          await db.transaction((txn) async {
            for (final item in dueItems) {
              final nextRetry = item.retryCount + 1;
              final exhausted = _backoffPolicy.isExhausted(nextRetry);
              final retryAt = exhausted
                  ? null
                  : _backoffPolicy
                      .nextRetryTimeUtc(nextRetry)
                      .toIso8601String();
              await _syncQueueDao.scheduleRetry(
                txn,
                id: item.id,
                retryCount: nextRetry,
                nextRetryAt: retryAt,
                lastError: mapped.message,
                permanentFailure: exhausted,
              );
            }
          });
          final pending = await getPendingCount();
          return SyncResult(
            pushedCount: pushed,
            pendingRemaining: pending,
            errorMessage: mapped.message,
          );
        }
      }

      // 2. Pull Phase — Fetch incremental server deltas since watermark
      final sinceIso = await _syncQueueDao.getMetadata(db, _watermarkKey);
      final remoteProfile = await _profileRemoteApi.fetchProfile(userId);
      final remoteSettings = await _profileRemoteApi.fetchSettings(
        userId,
        biometricEnabled: biometricEnabled,
        pinEnabled: pinEnabled,
      );
      final remoteCategories =
          await _budgetRemoteApi.fetchCategoriesDelta(sinceIsoUtc: sinceIso);

      final allLocalCategories =
          await _categoryDao.getActiveCategories(db, userId);
      final catNameById = <String, String>{
        for (final c in allLocalCategories) c.id: c.name,
        for (final c in remoteCategories) c.id: c.name,
      };

      final remoteWallets =
          await _walletRemoteApi.fetchDelta(sinceIsoUtc: sinceIso);
      final remoteBudgets = await _budgetRemoteApi.fetchBudgetsDelta(
        sinceIsoUtc: sinceIso,
        categoryNameById: catNameById,
      );
      final remoteTransactions = await _transactionRemoteApi.fetchDelta(
        sinceIsoUtc: sinceIso,
        categoryNameById: catNameById,
      );

      final syncCompletedAt = DateTime.now().toUtc().toIso8601String();

      await db.transaction((txn) async {
        if (remoteProfile != null) {
          final local = await _profileDao.getProfile(txn, userId);
          if (_conflictResolver.shouldAcceptRemoteRecord(
            localSyncStatus: local?.syncStatus,
            localVersion: local?.version,
            localUpdatedAtIso: local?.updatedAt,
            remoteVersion: remoteProfile.version,
            remoteUpdatedAtIso: remoteProfile.updatedAt,
          )) {
            await _profileDao.upsertProfile(txn, remoteProfile);
            pulled++;
          }
        }

        if (remoteSettings != null) {
          final local = await _profileDao.getSettings(txn, userId);
          if (_conflictResolver.shouldAcceptRemoteRecord(
            localSyncStatus: local?.syncStatus,
            localVersion: local?.version,
            localUpdatedAtIso: local?.updatedAt,
            remoteVersion: remoteSettings.version,
            remoteUpdatedAtIso: remoteSettings.updatedAt,
          )) {
            await _profileDao.upsertSettings(txn, remoteSettings);
            pulled++;
          }
        }

        for (final cat in remoteCategories) {
          await _categoryDao.upsertCategory(txn, cat);
          pulled++;
        }

        for (final wallet in remoteWallets) {
          await _walletDao.upsertFromCloudIfClean(txn, wallet);
          pulled++;
        }

        for (final budget in remoteBudgets) {
          await _budgetDao.upsertBudget(txn, budget);
          pulled++;
        }

        for (final tx in remoteTransactions) {
          final local = await _transactionDao.getById(txn, tx.id);
          if (_conflictResolver.shouldAcceptRemoteRecord(
            localSyncStatus: local?.syncStatus,
            localVersion: local?.version,
            localUpdatedAtIso: local?.updatedAt,
            remoteVersion: tx.version,
            remoteUpdatedAtIso: tx.updatedAt,
          )) {
            await _transactionDao.upsertTransaction(txn, tx);
            pulled++;
          }
        }

        await _syncQueueDao.setMetadata(
          txn,
          key: _watermarkKey,
          value: syncCompletedAt,
          updatedAt: syncCompletedAt,
        );
      });

      final remaining = await getPendingCount();
      return SyncResult(
        pushedCount: pushed,
        pulledCount: pulled,
        pendingRemaining: remaining,
      );
    } catch (e) {
      final mapped = ErrorMapper.map(e);
      LogSanitizer.logSafe('SyncEngine', 'Sync interrupted: ${mapped.message}');
      final pending = await getPendingCount();
      return SyncResult(
        pushedCount: pushed,
        pulledCount: pulled,
        pendingRemaining: pending,
        requiresReauth: mapped is AuthException && mapped.requiresReauth,
        errorMessage: mapped.message,
      );
    } finally {
      _isSyncing = false;
    }
  }

  Future<void> _markLocalEntitySynced(
    DatabaseExecutor txn,
    SyncMutationModel item,
  ) async {
    final table = switch (item.entityType) {
      SyncEntityType.profile => 'profiles',
      SyncEntityType.userSettings => 'user_settings',
      SyncEntityType.wallet => 'wallets',
      SyncEntityType.category => 'categories',
      SyncEntityType.budget => 'budgets',
      SyncEntityType.transaction => 'transactions',
      SyncEntityType.transferPair => 'transactions',
    };
    final idCol = switch (item.entityType) {
      SyncEntityType.userSettings => 'user_id',
      SyncEntityType.transferPair => 'transfer_group_id',
      _ => 'id',
    };
    await txn.update(
      table,
      {'sync_status': 'synced'},
      where: '$idCol = ?',
      whereArgs: [item.entityId],
    );
  }
}
