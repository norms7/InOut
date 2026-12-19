import 'dart:async';
import 'dart:convert';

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
import 'sync_batch_acknowledgement.dart';
import 'sync_acknowledgement_applier.dart';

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
  final SyncAcknowledgementApplier _acknowledgementApplier;
  final BackoffPolicy _backoffPolicy;

  bool _isSyncing = false;
  bool _isChangingAccount = false;
  Completer<void>? _syncCompleted;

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
        _acknowledgementApplier = SyncAcknowledgementApplier(syncQueueDao),
        _backoffPolicy = backoffPolicy ?? BackoffPolicy();

  bool get isSyncing => _isSyncing;

  Future<T> withAccountTransition<T>(
    Future<T> Function() transition,
  ) async {
    if (_isChangingAccount) {
      throw StateError('An account transition is already in progress.');
    }

    _isChangingAccount = true;
    try {
      await _syncCompleted?.future;
      return await transition();
    } finally {
      _isChangingAccount = false;
    }
  }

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
    if (_isChangingAccount) {
      return const SyncResult(
        errorMessage: 'Synchronization is paused while the account changes.',
      );
    }
    if (_isSyncing) {
      final pending = await getPendingCount();
      return SyncResult(pendingRemaining: pending);
    }

    _isSyncing = true;
    final syncCompleted = Completer<void>();
    _syncCompleted = syncCompleted;
    var pushed = 0;
    var pulled = 0;
    var hadConflicts = false;
    var hadRejectedMutations = false;

    try {
      if (!_dbManager.isOpen) {
        return const SyncResult(skippedOffline: true);
      }
      if (_dbManager.activeUserId != userId) {
        return const SyncResult(
          errorMessage:
              'The active local account does not match the requested sync account.',
        );
      }
      if (!SupabaseClientProvider.isInitialized) {
        return const SyncResult(skippedOffline: true);
      }

      final authenticatedUserId = _authRemoteApi.currentUser?.id;
      if (authenticatedUserId != null && authenticatedUserId != userId) {
        return const SyncResult(
          errorMessage:
              'The authenticated account does not match the requested sync account.',
        );
      }

      final online = await _connectivity.hasInternetConnection();
      if (!online) {
        final pending = await getPendingCount();
        return SyncResult(skippedOffline: true, pendingRemaining: pending);
      }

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
      if (_authRemoteApi.currentUser?.id != userId) {
        return SyncResult(
          pendingRemaining: await getPendingCount(),
          errorMessage:
              'The authenticated account changed before synchronization.',
        );
      }

      final db = _dbManager.database;
      await _syncQueueDao.recoverInFlight(db);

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
                  'entity_type':
                      SyncMutationModel.entityTypeToSql(m.entityType),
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
          final response = await _syncRemoteApi.syncBatch(batchPayload);
          final acknowledgements = SyncBatchAcknowledgement.parse(
            dueItems.map((item) => item.id),
            response,
          );
          final acknowledgementById = {
            for (final acknowledgement in acknowledgements)
              acknowledgement['client_mutation_id'] as String: acknowledgement,
          };
          await db.transaction((txn) async {
            final result = await _acknowledgementApplier.apply(
              txn,
              mutations: dueItems,
              acknowledgements: acknowledgementById,
            );
            pushed += result.pushedCount;
            hadConflicts = result.hadConflicts || hadConflicts;
            hadRejectedMutations =
                result.hadRejectedMutations || hadRejectedMutations;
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
      final syncCompletedAt = await _syncRemoteApi.fetchServerTimeUtc();
      final remoteProfile = await _profileRemoteApi.fetchProfile(userId);
      final remoteSettings = await _profileRemoteApi.fetchSettings(
        userId,
        biometricEnabled: biometricEnabled,
        pinEnabled: pinEnabled,
      );
      final remoteCategories = await _budgetRemoteApi.fetchCategoriesDelta(
        sinceIsoUtc: sinceIso,
        throughIsoUtc: syncCompletedAt,
      );

      final allLocalCategories =
          await _categoryDao.getActiveCategories(db, userId);
      final catNameById = <String, String>{
        for (final c in allLocalCategories) c.id: c.name,
        for (final c in remoteCategories) c.id: c.name,
      };

      final remoteWallets = await _walletRemoteApi.fetchDelta(
        sinceIsoUtc: sinceIso,
        throughIsoUtc: syncCompletedAt,
      );
      final remoteBudgets = await _budgetRemoteApi.fetchBudgetsDelta(
        sinceIsoUtc: sinceIso,
        throughIsoUtc: syncCompletedAt,
        categoryNameById: catNameById,
      );
      final remoteTransactions = await _transactionRemoteApi.fetchDelta(
        sinceIsoUtc: sinceIso,
        throughIsoUtc: syncCompletedAt,
        categoryNameById: catNameById,
      );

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
          if (await _categoryDao.upsertFromCloudIfClean(txn, cat)) {
            pulled++;
          }
        }

        for (final wallet in remoteWallets) {
          await _walletDao.upsertFromCloudIfClean(txn, wallet);
          pulled++;
        }

        for (final budget in remoteBudgets) {
          final local = await txn.query(
            'budgets',
            columns: ['sync_status'],
            where: 'id = ?',
            whereArgs: [budget.id],
            limit: 1,
          );
          if (local.isNotEmpty && local.first['sync_status'] == 'pending') {
            continue;
          }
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
        errorMessage: hadConflicts
            ? 'A transaction changed on another device. The local and remote versions were preserved for resolution.'
            : hadRejectedMutations
                ? 'A transaction could not sync because the wallet balance changed. The local record remains saved.'
                : null,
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
      _syncCompleted = null;
      syncCompleted.complete();
    }
  }
}
