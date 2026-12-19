import 'dart:convert';

import '../core/errors/app_exception.dart';
import '../core/utils/uuid_generator.dart';
import '../data_sources/local/daos/sync_queue_dao.dart';
import '../data_sources/local/daos/wallet_dao.dart';
import '../data_sources/local/local_database_manager.dart';
import '../models/sync_mutation_model.dart';
import '../models/wallet_model.dart';

class WalletRepository {
  final LocalDatabaseManager _dbManager;
  final WalletDao _walletDao;
  final SyncQueueDao _syncQueueDao;

  WalletRepository({
    required LocalDatabaseManager dbManager,
    required WalletDao walletDao,
    required SyncQueueDao syncQueueDao,
  })  : _dbManager = dbManager,
        _walletDao = walletDao,
        _syncQueueDao = syncQueueDao;

  Future<List<WalletModel>> loadActiveWallets(String userId) {
    return _walletDao.getActiveWallets(_dbManager.database, userId);
  }

  Future<WalletModel> createWallet(WalletModel wallet) async {
    final db = _dbManager.database;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final record = wallet.copyWith(
      id: wallet.id.isEmpty ? UuidGenerator.v4() : wallet.id,
      sortOrder: wallet.theme == WalletTheme.cash ? 0 : wallet.sortOrder,
      createdAt: wallet.createdAt.isEmpty ? nowIso : wallet.createdAt,
      updatedAt: nowIso,
      syncStatus: LocalSyncStatus.pending,
    );

    await db.transaction((txn) async {
      await _walletDao.upsertWallet(txn, record);
      await _syncQueueDao.enqueue(
        txn,
        SyncMutationModel(
          id: UuidGenerator.v4(),
          entityType: SyncEntityType.wallet,
          entityId: record.id,
          operation: SyncOperation.upsert,
          payloadJson: jsonEncode(record.toRemotePayload()),
          baseVersion: record.version,
          createdAt: nowIso,
        ),
      );
    });

    return record;
  }

  Future<void> softDeleteWallet({
    required String userId,
    required String walletId,
  }) async {
    final db = _dbManager.database;
    final nowIso = DateTime.now().toUtc().toIso8601String();

    await db.transaction((txn) async {
      final wallet = await _walletDao.getWalletById(txn, walletId);
      if (wallet == null ||
          wallet.deletedAt != null ||
          wallet.userId != userId) {
        throw const ValidationException('Selected wallet could not be found.');
      }
      final active = await _walletDao.getActiveWallets(txn, userId);
      if (active.length <= 1) {
        throw const ValidationException(
          'You must keep at least one active wallet.',
          code: 'last_wallet',
        );
      }
      final activeTransferLegs = await txn.query(
        'transactions',
        columns: ['id'],
        where: 'wallet_id = ? AND user_id = ? '
            'AND transfer_group_id IS NOT NULL AND deleted_at IS NULL',
        whereArgs: [walletId, userId],
        limit: 1,
      );
      if (activeTransferLegs.isNotEmpty) {
        throw const ValidationException(
          'Delete paired transfers before deleting this wallet.',
          code: 'wallet_has_transfers',
        );
      }
      await _walletDao.softDeleteWalletAndTransactions(
        txn,
        walletId: walletId,
        userId: userId,
        deletedAt: nowIso,
      );
      await _syncQueueDao.enqueue(
        txn,
        SyncMutationModel(
          id: UuidGenerator.v4(),
          entityType: SyncEntityType.wallet,
          entityId: walletId,
          operation: SyncOperation.delete,
          payloadJson: jsonEncode({'wallet_id': walletId}),
          createdAt: nowIso,
        ),
      );
    });
  }
}
