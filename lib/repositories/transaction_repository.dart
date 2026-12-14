import 'dart:convert';

import '../core/errors/app_exception.dart';
import '../core/money/money.dart';
import '../core/utils/uuid_generator.dart';
import '../data_sources/local/daos/sync_queue_dao.dart';
import '../data_sources/local/daos/transaction_dao.dart';
import '../data_sources/local/daos/wallet_dao.dart';
import '../data_sources/local/local_database_manager.dart';
import '../models/sync_mutation_model.dart';
import '../models/transaction_model.dart';
import 'category_repository.dart';

class TransferExecutionResult {
  final TransactionModel outTransaction;
  final TransactionModel inTransaction;

  const TransferExecutionResult({
    required this.outTransaction,
    required this.inTransaction,
  });
}

class TransactionRepository {
  final LocalDatabaseManager _dbManager;
  final TransactionDao _transactionDao;
  final WalletDao _walletDao;
  final SyncQueueDao _syncQueueDao;
  final CategoryRepository _categoryRepository;

  TransactionRepository({
    required LocalDatabaseManager dbManager,
    required TransactionDao transactionDao,
    required WalletDao walletDao,
    required SyncQueueDao syncQueueDao,
    required CategoryRepository categoryRepository,
  })  : _dbManager = dbManager,
        _transactionDao = transactionDao,
        _walletDao = walletDao,
        _syncQueueDao = syncQueueDao,
        _categoryRepository = categoryRepository;

  Future<List<TransactionModel>> loadTransactions(
    String userId, {
    String? searchQuery,
    String? walletId,
    String? categoryName,
    TransactionType? type,
    int? limit,
  }) {
    return _transactionDao.getTransactions(
      _dbManager.database,
      userId,
      searchQuery: searchQuery,
      walletId: walletId,
      categoryName: categoryName,
      type: type,
      limit: limit,
    );
  }

  Future<TransactionModel> addTransaction({
    String? id,
    required String userId,
    required String title,
    required int amountCentavos,
    required TransactionType type,
    required String categoryName,
    required String walletId,
    required String date,
    required String timeLabel,
    String? notes,
  }) async {
    if (amountCentavos <= 0) {
      throw const ValidationException('Amount must be greater than zero.');
    }

    final db = _dbManager.database;
    final nowUtc = DateTime.now().toUtc();
    final nowIso = nowUtc.toIso8601String();
    final cleanNotes = (notes?.trim().isEmpty ?? true) ? null : notes!.trim();
    late TransactionModel created;

    await db.transaction((txn) async {
      final wallet = await _walletDao.getWalletById(txn, walletId);
      if (wallet == null || wallet.deletedAt != null || wallet.userId != userId) {
        throw const ValidationException('Selected wallet could not be found.');
      }

      final cat = await _categoryRepository.ensureCategory(
        txn,
        userId: userId,
        name: categoryName,
        kind: type == TransactionType.income ? 'income' : 'expense',
      );

      created = TransactionModel(
        id: (id != null && id.isNotEmpty) ? id : UuidGenerator.v4(),
        userId: userId,
        title: title.trim(),
        amount: Money.toMajorDouble(amountCentavos),
        amountCentavos: amountCentavos,
        type: type,
        category: cat.name,
        categoryId: cat.id,
        walletId: walletId,
        date: date,
        timeLabel: timeLabel,
        occurredAt: nowIso,
        notes: cleanNotes,
        isSeed: false,
        createdAt: nowIso,
        updatedAt: nowIso,
        syncStatus: LocalSyncStatus.pending,
      );

      await _transactionDao.upsertTransaction(txn, created);

      if (type == TransactionType.income) {
        await _walletDao.updateBalances(
          txn,
          walletId: walletId,
          balanceCentavos: wallet.balanceCentavos + amountCentavos,
          totalReceivedCentavos: wallet.totalReceivedCentavos + amountCentavos,
          totalSpentCentavos: wallet.totalSpentCentavos,
          updatedAt: nowIso,
        );
      } else {
        final nextBal = wallet.balanceCentavos - amountCentavos;
        await _walletDao.updateBalances(
          txn,
          walletId: walletId,
          balanceCentavos: nextBal < 0 ? 0 : nextBal,
          totalReceivedCentavos: wallet.totalReceivedCentavos,
          totalSpentCentavos: wallet.totalSpentCentavos + amountCentavos,
          updatedAt: nowIso,
        );
      }

      await _syncQueueDao.enqueue(
        txn,
        SyncMutationModel(
          id: UuidGenerator.v4(),
          entityType: SyncEntityType.transaction,
          entityId: created.id,
          operation: SyncOperation.upsert,
          payloadJson: jsonEncode(created.toRemoteRpcPayload()),
          baseVersion: created.version,
          createdAt: nowIso,
        ),
      );
    });

    return created;
  }

  Future<void> softDeleteTransaction({
    required String userId,
    required String transactionId,
  }) async {
    final db = _dbManager.database;
    final nowIso = DateTime.now().toUtc().toIso8601String();

    await db.transaction((txn) async {
      final target = await _transactionDao.getById(txn, transactionId);
      if (target == null ||
          target.deletedAt != null ||
          target.userId != userId) {
        return;
      }

      final wallet = await _walletDao.getWalletById(txn, target.walletId);
      if (wallet != null) {
        if (target.type == TransactionType.income) {
          final nextBal = wallet.balanceCentavos - target.amountCentavos;
          await _walletDao.updateBalances(
            txn,
            walletId: wallet.id,
            balanceCentavos: nextBal < 0 ? 0 : nextBal,
            totalReceivedCentavos:
                wallet.totalReceivedCentavos - target.amountCentavos,
            totalSpentCentavos: wallet.totalSpentCentavos,
            updatedAt: nowIso,
          );
        } else {
          await _walletDao.updateBalances(
            txn,
            walletId: wallet.id,
            balanceCentavos: wallet.balanceCentavos + target.amountCentavos,
            totalReceivedCentavos: wallet.totalReceivedCentavos,
            totalSpentCentavos:
                wallet.totalSpentCentavos - target.amountCentavos,
            updatedAt: nowIso,
          );
        }
      }

      await _transactionDao.softDeleteTransaction(
        txn,
        id: transactionId,
        deletedAt: nowIso,
      );

      await _syncQueueDao.enqueue(
        txn,
        SyncMutationModel(
          id: UuidGenerator.v4(),
          entityType: SyncEntityType.transaction,
          entityId: transactionId,
          operation: SyncOperation.delete,
          payloadJson: jsonEncode({'transaction_id': transactionId}),
          baseVersion: target.version,
          createdAt: nowIso,
        ),
      );
    });
  }

  Future<TransferExecutionResult?> transferFunds({
    String? transferGroupId,
    String? outTxId,
    String? inTxId,
    required String userId,
    required String fromWalletId,
    required String toWalletId,
    required int amountCentavos,
    required String date,
    required String timeLabel,
    String? note,
  }) async {
    if (fromWalletId == toWalletId || amountCentavos <= 0) {
      return null;
    }

    final db = _dbManager.database;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    TransferExecutionResult? result;

    await db.transaction((txn) async {
      final source = await _walletDao.getWalletById(txn, fromWalletId);
      final dest = await _walletDao.getWalletById(txn, toWalletId);
      if (source == null ||
          dest == null ||
          source.deletedAt != null ||
          dest.deletedAt != null ||
          source.userId != userId ||
          dest.userId != userId ||
          source.balanceCentavos < amountCentavos) {
        return;
      }

      final transferCat = await _categoryRepository.ensureCategory(
        txn,
        userId: userId,
        name: 'Transfer',
        kind: 'transfer',
        iconKey: 'swap_horiz',
        isSystem: true,
      );

      final groupId = (transferGroupId != null && transferGroupId.isNotEmpty)
          ? transferGroupId
          : UuidGenerator.v4();
      final resolvedOutId =
          (outTxId != null && outTxId.isNotEmpty) ? outTxId : UuidGenerator.v4();
      final resolvedInId =
          (inTxId != null && inTxId.isNotEmpty) ? inTxId : UuidGenerator.v4();
      final cleanNote = (note?.trim().isNotEmpty ?? false) ? note!.trim() : null;

      final outTx = TransactionModel(
        id: resolvedOutId,
        userId: userId,
        title: 'Transfer to ${dest.shortName}',
        amount: Money.toMajorDouble(amountCentavos),
        amountCentavos: amountCentavos,
        type: TransactionType.expense,
        category: transferCat.name,
        categoryId: transferCat.id,
        walletId: fromWalletId,
        date: date,
        timeLabel: timeLabel,
        occurredAt: nowIso,
        notes: cleanNote ?? 'Moved from ${source.name} to ${dest.name}',
        transferGroupId: groupId,
        createdAt: nowIso,
        updatedAt: nowIso,
        syncStatus: LocalSyncStatus.pending,
      );

      final inTx = TransactionModel(
        id: resolvedInId,
        userId: userId,
        title: 'Transfer from ${source.shortName}',
        amount: Money.toMajorDouble(amountCentavos),
        amountCentavos: amountCentavos,
        type: TransactionType.income,
        category: transferCat.name,
        categoryId: transferCat.id,
        walletId: toWalletId,
        date: date,
        timeLabel: timeLabel,
        occurredAt: nowIso,
        notes: cleanNote ?? 'Received from ${source.name}',
        transferGroupId: groupId,
        createdAt: nowIso,
        updatedAt: nowIso,
        syncStatus: LocalSyncStatus.pending,
      );

      await _transactionDao.upsertTransaction(txn, outTx);
      await _transactionDao.upsertTransaction(txn, inTx);

      await _walletDao.updateBalances(
        txn,
        walletId: source.id,
        balanceCentavos: source.balanceCentavos - amountCentavos,
        totalReceivedCentavos: source.totalReceivedCentavos,
        totalSpentCentavos: source.totalSpentCentavos + amountCentavos,
        updatedAt: nowIso,
      );

      await _walletDao.updateBalances(
        txn,
        walletId: dest.id,
        balanceCentavos: dest.balanceCentavos + amountCentavos,
        totalReceivedCentavos: dest.totalReceivedCentavos + amountCentavos,
        totalSpentCentavos: dest.totalSpentCentavos,
        updatedAt: nowIso,
      );

      await _syncQueueDao.enqueue(
        txn,
        SyncMutationModel(
          id: UuidGenerator.v4(),
          entityType: SyncEntityType.transferPair,
          entityId: groupId,
          operation: SyncOperation.transfer,
          payloadJson: jsonEncode({
            'from_wallet_id': fromWalletId,
            'to_wallet_id': toWalletId,
            'out_tx_id': resolvedOutId,
            'in_tx_id': resolvedInId,
            'amount_centavos': amountCentavos,
            'tx_date': date,
            'time_label': timeLabel,
            'note': cleanNote,
          }),
          createdAt: nowIso,
        ),
      );

      result = TransferExecutionResult(outTransaction: outTx, inTransaction: inTx);
    });

    return result;
  }
}
