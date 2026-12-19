import 'dart:convert';

import 'package:sqflite_sqlcipher/sqflite.dart';

import '../core/errors/app_exception.dart';
import '../core/utils/uuid_generator.dart';
import '../data_sources/local/daos/sync_queue_dao.dart';
import '../data_sources/local/daos/transaction_dao.dart';
import '../data_sources/local/daos/wallet_dao.dart';
import '../data_sources/local/local_database_manager.dart';
import '../models/sync_mutation_model.dart';
import '../models/transaction_conflict_model.dart';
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

class _WalletEffect {
  int balance = 0;
  int received = 0;
  int spent = 0;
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

  Future<List<TransactionConflictModel>> loadOpenConflicts(
    String userId,
  ) async {
    _ensureActiveAccount(userId);
    final db = _dbManager.database;
    final rows = await _syncQueueDao.getOpenTransactionConflicts(db);
    final conflicts = <TransactionConflictModel>[];
    for (final row in rows) {
      final entityId = row['entity_id'] as String;
      final entityType = SyncMutationModel.entityTypeFromSql(
        row['entity_type'] as String,
      );
      final operation = SyncMutationModel.operationFromSql(
        row['operation'] as String,
      );
      final remoteVersion = (row['remote_version'] as int?) ?? 0;

      if (entityType == SyncEntityType.transferPair) {
        final localPair = await _transactionDao.getByTransferGroupId(
          db,
          userId: userId,
          transferGroupId: entityId,
        );
        final remotePair = await _parseRemoteTransferSnapshot(
          db,
          jsonDecode(row['remote_payload_json'] as String),
          userId: userId,
          transferGroupId: entityId,
          remoteVersion: remoteVersion,
        );
        conflicts.add(
          TransactionConflictModel(
            mutationId: row['client_mutation_id'] as String,
            entityId: entityId,
            entityType: entityType,
            operation: operation,
            remoteVersion: remoteVersion,
            createdAt: row['created_at'] as String,
            localTransaction: null,
            remoteTransaction: null,
            localTransferTransactions: localPair,
            remoteTransferTransactions: remotePair ?? const [],
            transferSnapshotValid: remotePair != null,
          ),
        );
        continue;
      }

      final local = await _transactionDao.getById(db, entityId);
      if (local != null && local.userId != userId) {
        throw const ValidationException(
          'A transaction conflict belongs to a different account.',
        );
      }

      final remote = await _parseRemoteSnapshot(
        db,
        jsonDecode(row['remote_payload_json'] as String),
        userId: userId,
        entityId: entityId,
        remoteVersion: remoteVersion,
      );

      conflicts.add(
        TransactionConflictModel(
          mutationId: row['client_mutation_id'] as String,
          entityId: entityId,
          operation: operation,
          remoteVersion: remoteVersion,
          createdAt: row['created_at'] as String,
          localTransaction: local,
          remoteTransaction: remote,
        ),
      );
    }
    return conflicts;
  }

  Future<void> resolveConflict({
    required String userId,
    required String mutationId,
    required bool keepLocal,
  }) async {
    _ensureActiveAccount(userId);
    final db = _dbManager.database;
    await db.transaction((txn) async {
      final conflict = await _syncQueueDao.getConflict(txn, mutationId);
      final mutation = await _syncQueueDao.getMutation(txn, mutationId);
      if (conflict == null || mutation == null) {
        throw const ValidationException(
          'This conflict is no longer available for resolution.',
        );
      }

      if (conflict['entity_type'] == 'transfer_pair') {
        await _resolveTransferConflict(
          txn,
          userId: userId,
          conflict: conflict,
          mutation: mutation,
          keepLocal: keepLocal,
        );
        return;
      }

      if (conflict['entity_type'] != 'transaction' ||
          mutation.entityType != SyncEntityType.transaction ||
          (mutation.operation != SyncOperation.upsert &&
              mutation.operation != SyncOperation.delete) ||
          mutation.status != SyncQueueItemStatus.failedPermanent) {
        throw const ValidationException(
          'This transaction conflict is no longer available for resolution.',
        );
      }

      final local = await _transactionDao.getById(txn, mutation.entityId);
      if (local == null || local.userId != userId) {
        throw const ValidationException(
          'The local transaction is unavailable for this account.',
        );
      }
      if (local.transferGroupId != null) {
        throw const ValidationException(
          'Linked transfer conflicts cannot be resolved one transaction at a time.',
        );
      }

      final remoteVersion = (conflict['remote_version'] as int?) ?? 0;
      final remote = await _parseRemoteSnapshot(
        txn,
        jsonDecode(conflict['remote_payload_json'] as String),
        userId: userId,
        entityId: mutation.entityId,
        remoteVersion: remoteVersion,
      );
      if (remote?.transferGroupId != null) {
        throw const ValidationException(
          'Linked transfer conflicts cannot be resolved one transaction at a time.',
        );
      }

      if (keepLocal) {
        await _transactionDao.upsertTransaction(
          txn,
          local.copyWith(
            version: remoteVersion,
            syncStatus: LocalSyncStatus.pending,
          ),
        );
        await _syncQueueDao.requeueResolvedMutation(
          txn,
          mutationId: mutationId,
          baseVersion: remoteVersion,
        );
        await _syncQueueDao.resolveConflict(
          txn,
          mutationId: mutationId,
          resolution: 'local',
        );
        return;
      }

      await _applyTransactionEffect(txn, local, remote, userId);
      if (remote != null) {
        await _transactionDao.upsertTransaction(txn, remote);
      } else {
        await _transactionDao.upsertTransaction(
          txn,
          local.copyWith(
            deletedAt: DateTime.now().toUtc().toIso8601String(),
            syncStatus: LocalSyncStatus.synced,
            version: 0,
          ),
        );
      }
      await _syncQueueDao.resolveConflict(
        txn,
        mutationId: mutationId,
        resolution: 'remote',
      );
    });
  }

  Future<void> _resolveTransferConflict(
    DatabaseExecutor txn, {
    required String userId,
    required Map<String, Object?> conflict,
    required SyncMutationModel mutation,
    required bool keepLocal,
  }) async {
    if (conflict['entity_id'] != mutation.entityId ||
        mutation.entityType != SyncEntityType.transferPair ||
        mutation.operation != SyncOperation.delete ||
        mutation.status != SyncQueueItemStatus.failedPermanent) {
      throw const ValidationException(
        'This paired transfer conflict is not available for resolution.',
      );
    }

    final localPair = await _transactionDao.getByTransferGroupId(
      txn,
      userId: userId,
      transferGroupId: mutation.entityId,
    );
    final remoteVersion = (conflict['remote_version'] as int?) ?? 0;
    final remotePair = await _parseRemoteTransferSnapshot(
      txn,
      jsonDecode(conflict['remote_payload_json'] as String),
      userId: userId,
      transferGroupId: mutation.entityId,
      remoteVersion: remoteVersion,
    );
    final pairConflict = TransactionConflictModel(
      mutationId: mutation.id,
      entityId: mutation.entityId,
      entityType: SyncEntityType.transferPair,
      operation: mutation.operation,
      remoteVersion: remoteVersion,
      createdAt: conflict['created_at'] as String,
      localTransaction: null,
      remoteTransaction: null,
      localTransferTransactions: localPair,
      remoteTransferTransactions: remotePair ?? const [],
      transferSnapshotValid: remotePair != null,
    );
    if (!pairConflict.canResolve) {
      throw const ValidationException(
        'This transfer conflict does not contain two matching, consistent pairs.',
      );
    }

    final remoteById = {
      for (final transaction in remotePair!) transaction.id: transaction,
    };
    if (keepLocal) {
      if (pairConflict.remoteTransferIsDeleted) {
        for (final local in localPair) {
          await _transactionDao.upsertTransaction(
            txn,
            local.copyWith(
              version: remoteById[local.id]!.version,
              syncStatus: LocalSyncStatus.synced,
            ),
          );
        }
        await _syncQueueDao.resolveConflict(
          txn,
          mutationId: mutation.id,
          resolution: 'local',
        );
        return;
      }

      final payload = jsonDecode(mutation.payloadJson);
      if (payload is! Map<String, dynamic> ||
          payload['transfer_group_id'] != mutation.entityId) {
        throw const FormatException(
          'The local transfer deletion payload is invalid.',
        );
      }
      final outgoing = localPair.singleWhere(
        (transaction) => transaction.type == TransactionType.expense,
      );
      final incoming = localPair.singleWhere(
        (transaction) => transaction.type == TransactionType.income,
      );
      if (payload['out_transaction_id'] != outgoing.id ||
          payload['in_transaction_id'] != incoming.id) {
        throw const FormatException(
          'The local transfer deletion payload does not match its pair.',
        );
      }
      payload['out_base_version'] = remoteById[outgoing.id]!.version;
      payload['in_base_version'] = remoteById[incoming.id]!.version;

      for (final local in localPair) {
        await _transactionDao.upsertTransaction(
          txn,
          local.copyWith(
            version: remoteById[local.id]!.version,
            syncStatus: LocalSyncStatus.pending,
          ),
        );
      }
      await _syncQueueDao.requeueResolvedTransferDelete(
        txn,
        mutationId: mutation.id,
        payloadJson: jsonEncode(payload),
        baseVersion: remoteVersion,
      );
      await _syncQueueDao.resolveConflict(
        txn,
        mutationId: mutation.id,
        resolution: 'local',
      );
      return;
    }

    await _applyTransactionEffects(
      txn,
      localTransactions: localPair,
      remoteTransactions: remotePair,
      userId: userId,
    );
    for (final remote in remotePair) {
      await _transactionDao.upsertTransaction(
        txn,
        remote.copyWith(syncStatus: LocalSyncStatus.synced),
      );
    }
    await _syncQueueDao.resolveConflict(
      txn,
      mutationId: mutation.id,
      resolution: 'remote',
    );
  }

  Future<TransactionModel?> _parseRemoteSnapshot(
    DatabaseExecutor db,
    dynamic decoded, {
    required String userId,
    required String entityId,
    required int remoteVersion,
  }) async {
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid remote transaction snapshot.');
    }
    if (decoded.isEmpty) {
      if (remoteVersion != 0) {
        throw const FormatException(
          'An absent remote transaction must have version zero.',
        );
      }
      return null;
    }
    if (decoded['user_id'] != userId || decoded['id'] != entityId) {
      throw const ValidationException(
        'The server conflict snapshot does not match this account.',
      );
    }
    if (decoded['amount_centavos'] is! int ||
        decoded['version'] is! int ||
        decoded['version'] != remoteVersion) {
      throw const FormatException(
        'The server transaction snapshot has invalid integer values.',
      );
    }
    final categoryId = decoded['category_id'] as String?;
    if (categoryId == null) {
      throw const FormatException(
        'The server transaction snapshot is missing its category.',
      );
    }
    final categoryName = await _transactionDao.getCategoryName(
      db,
      categoryId: categoryId,
      userId: userId,
    );
    if (categoryName == null) {
      throw const ValidationException(
        'The server transaction category is unavailable locally.',
      );
    }
    return TransactionModel.fromJson(
      decoded,
      resolvedCategoryName: categoryName,
    );
  }

  Future<List<TransactionModel>?> _parseRemoteTransferSnapshot(
    DatabaseExecutor db,
    dynamic decoded, {
    required String userId,
    required String transferGroupId,
    required int remoteVersion,
  }) async {
    if (decoded is! Map<String, dynamic> ||
        decoded['transfer_group_id'] != transferGroupId ||
        decoded['transactions'] is! List) {
      return null;
    }
    final rows = decoded['transactions'] as List;
    if (rows.length != 2) return null;

    final transactions = <TransactionModel>[];
    for (final row in rows) {
      if (row is! Map<String, dynamic> ||
          row['id'] is! String ||
          row['user_id'] != userId ||
          row['wallet_id'] is! String ||
          row['category_id'] is! String ||
          row['title'] is! String ||
          row['amount_centavos'] is! int ||
          row['type'] is! String ||
          !const ['expense', 'income'].contains(row['type']) ||
          row['tx_date'] is! String ||
          row['time_label'] is! String ||
          row['transfer_group_id'] != transferGroupId ||
          row['version'] is! int ||
          (row['occurred_at'] != null && row['occurred_at'] is! String) ||
          (row['notes'] != null && row['notes'] is! String) ||
          (row['created_at'] != null && row['created_at'] is! String) ||
          (row['updated_at'] != null && row['updated_at'] is! String) ||
          (row['deleted_at'] != null && row['deleted_at'] is! String) ||
          (row['is_seed'] != null && row['is_seed'] is! bool)) {
        return null;
      }
      final categoryId = row['category_id'] as String;
      final categoryName = await _transactionDao.getCategoryName(
        db,
        categoryId: categoryId,
        userId: userId,
      );
      if (categoryName == null) return null;
      transactions.add(
        TransactionModel.fromJson(
          row,
          resolvedCategoryName: categoryName,
        ),
      );
    }

    final validPair = TransactionConflictModel(
      mutationId: '',
      entityId: transferGroupId,
      entityType: SyncEntityType.transferPair,
      operation: SyncOperation.delete,
      remoteVersion: remoteVersion,
      createdAt: '',
      localTransaction: null,
      remoteTransaction: null,
      remoteTransferTransactions: transactions,
    );
    if (transactions.any((transaction) => transaction.userId != userId) ||
        transactions.map((transaction) => transaction.id).toSet().length != 2 ||
        transactions.map((transaction) => transaction.version).reduce(
                  (left, right) => left > right ? left : right,
                ) !=
            remoteVersion ||
        !validPair.hasValidRemoteTransferPair) {
      return null;
    }
    return transactions;
  }

  void _ensureActiveAccount(String userId) {
    if (_dbManager.activeUserId != userId) {
      throw const ValidationException(
        'The active local account does not match this transaction.',
      );
    }
  }

  Future<void> _applyTransactionEffect(
    DatabaseExecutor txn,
    TransactionModel local,
    TransactionModel? remote,
    String userId,
  ) {
    return _applyTransactionEffects(
      txn,
      localTransactions: [local],
      remoteTransactions: remote == null ? const [] : [remote],
      userId: userId,
    );
  }

  Future<void> _applyTransactionEffects(
    DatabaseExecutor txn, {
    required Iterable<TransactionModel> localTransactions,
    required Iterable<TransactionModel> remoteTransactions,
    required String userId,
  }) async {
    final deltas = <String, _WalletEffect>{};
    void addEffect(TransactionModel? transaction, int multiplier) {
      if (transaction == null || transaction.deletedAt != null) return;
      final effect = deltas.putIfAbsent(
        transaction.walletId,
        _WalletEffect.new,
      );
      final sign = transaction.type == TransactionType.income ? 1 : -1;
      effect.balance += multiplier * sign * transaction.amountCentavos;
      if (transaction.type == TransactionType.income) {
        effect.received += multiplier * transaction.amountCentavos;
      } else {
        effect.spent += multiplier * transaction.amountCentavos;
      }
    }

    for (final local in localTransactions) {
      addEffect(local, -1);
    }
    for (final remote in remoteTransactions) {
      addEffect(remote, 1);
    }
    for (final entry in deltas.entries) {
      final wallet = await _walletDao.getWalletById(txn, entry.key);
      if (wallet == null ||
          wallet.deletedAt != null ||
          wallet.userId != userId) {
        throw const ValidationException(
          'A wallet for the server transaction is unavailable.',
        );
      }
      final effect = entry.value;
      final balance = wallet.balanceCentavos + effect.balance;
      final received = wallet.totalReceivedCentavos + effect.received;
      final spent = wallet.totalSpentCentavos + effect.spent;
      if (balance < 0 || received < 0 || spent < 0) {
        throw const ValidationException(
          'This transaction change would create an invalid wallet balance.',
        );
      }
      await _walletDao.updateBalances(
        txn,
        walletId: wallet.id,
        balanceCentavos: balance,
        totalReceivedCentavos: received,
        totalSpentCentavos: spent,
        updatedAt: DateTime.now().toUtc().toIso8601String(),
      );
    }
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
      if (wallet == null ||
          wallet.deletedAt != null ||
          wallet.userId != userId) {
        throw const ValidationException('Selected wallet could not be found.');
      }
      if (type == TransactionType.expense &&
          wallet.balanceCentavos < amountCentavos) {
        throw const ValidationException('Insufficient wallet balance.');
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
          balanceCentavos: nextBal,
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
          baseVersion: 0,
          createdAt: nowIso,
        ),
      );
    });

    return created;
  }

  Future<TransactionModel> updateTransaction({
    required String userId,
    required String transactionId,
    required String title,
    required int amountCentavos,
    required TransactionType type,
    required String categoryName,
    required String walletId,
    required String date,
    String? notes,
  }) async {
    if (amountCentavos <= 0 || title.trim().isEmpty || date.trim().isEmpty) {
      throw const ValidationException(
        'Enter a valid amount, description, and date.',
      );
    }

    _ensureActiveAccount(userId);
    final db = _dbManager.database;
    late TransactionModel updated;
    await db.transaction((txn) async {
      final current = await _transactionDao.getById(txn, transactionId);
      if (current == null ||
          current.deletedAt != null ||
          current.userId != userId) {
        throw const ValidationException(
          'This transaction is no longer available for editing.',
        );
      }
      if (current.transferGroupId != null) {
        throw const ValidationException(
          'Linked transfer entries cannot be edited one at a time.',
        );
      }
      if (await _syncQueueDao.hasOpenConflictForEntity(
        txn,
        entityType: 'transaction',
        entityId: transactionId,
      )) {
        throw const ValidationException(
          'Resolve the saved transaction conflict before editing.',
        );
      }

      final mutationRows = await _syncQueueDao.getMutationsForEntity(
        txn,
        entityType: 'transaction',
        entityId: transactionId,
      );
      final activeMutationRows = mutationRows.where((row) {
        final status = SyncMutationModel.statusFromSql(
          row['status'] as String,
        );
        return status != SyncQueueItemStatus.failedPermanent ||
            row['conflict_status'] != 'resolved';
      }).toList();
      if (activeMutationRows.any(
        (row) =>
            SyncMutationModel.statusFromSql(row['status'] as String) ==
            SyncQueueItemStatus.inFlight,
      )) {
        throw const ValidationException(
          'Wait for the current synchronization attempt before editing.',
        );
      }

      final failedMutations = activeMutationRows.where(
        (row) =>
            SyncMutationModel.statusFromSql(row['status'] as String) ==
            SyncQueueItemStatus.failedPermanent,
      );
      if (failedMutations.length > 1 ||
          (failedMutations.isNotEmpty && activeMutationRows.length != 1)) {
        throw const ValidationException(
          'Resolve pending synchronization errors before editing.',
        );
      }

      final failedMutation =
          failedMutations.isEmpty ? null : failedMutations.single;
      final queuedMutations = activeMutationRows
          .where(
            (row) =>
                SyncMutationModel.statusFromSql(row['status'] as String) ==
                SyncQueueItemStatus.queued,
          )
          .toList();
      final mutationToReuse = failedMutation ??
          (queuedMutations.isEmpty ? null : queuedMutations.first);
      final baseVersion = mutationToReuse == null
          ? current.version
          : (mutationToReuse['base_version'] as int?) ?? current.version;

      final wallet = await _walletDao.getWalletById(txn, walletId);
      if (wallet == null ||
          wallet.deletedAt != null ||
          wallet.userId != userId) {
        throw const ValidationException('Selected wallet could not be found.');
      }
      final category = await _categoryRepository.ensureCategory(
        txn,
        userId: userId,
        name: categoryName,
        kind: type == TransactionType.income ? 'income' : 'expense',
      );
      final nowIso = DateTime.now().toUtc().toIso8601String();
      final cleanNotes = (notes?.trim().isEmpty ?? true) ? null : notes!.trim();
      updated = TransactionModel(
        id: current.id,
        userId: current.userId,
        title: title.trim(),
        amountCentavos: amountCentavos,
        type: type,
        category: category.name,
        categoryId: category.id,
        walletId: walletId,
        date: date,
        timeLabel: current.timeLabel,
        occurredAt: current.occurredAt,
        notes: cleanNotes,
        transferGroupId: null,
        isSeed: current.isSeed,
        createdAt: current.createdAt,
        updatedAt: nowIso,
        syncStatus: LocalSyncStatus.pending,
        version: baseVersion + 1,
      );

      await _applyTransactionEffect(txn, current, updated, userId);
      await _transactionDao.upsertTransaction(txn, updated);

      final payloadJson = jsonEncode(updated.toRemoteRpcPayload());
      if (mutationToReuse != null) {
        final mutationId = mutationToReuse['id'] as String;
        await _syncQueueDao.updateMutationForTransactionEdit(
          txn,
          mutationId: mutationId,
          payloadJson: payloadJson,
          baseVersion: baseVersion,
        );
        for (final queued in queuedMutations.skip(1)) {
          await _syncQueueDao.deleteQueuedMutation(
            txn,
            queued['id'] as String,
          );
        }
      } else {
        await _syncQueueDao.enqueue(
          txn,
          SyncMutationModel(
            id: UuidGenerator.v4(),
            entityType: SyncEntityType.transaction,
            entityId: current.id,
            operation: SyncOperation.upsert,
            payloadJson: payloadJson,
            baseVersion: baseVersion,
            createdAt: nowIso,
          ),
        );
      }
    });
    return updated;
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
      if (target.transferGroupId != null) {
        final pair = await _transactionDao.getByTransferGroupId(
          txn,
          userId: userId,
          transferGroupId: target.transferGroupId!,
        );
        if (pair.length != 2 ||
            pair.any((transaction) => transaction.deletedAt != null)) {
          throw const ValidationException(
            'The transfer pair is incomplete and cannot be safely deleted.',
          );
        }

        final outgoing = pair
            .where((transaction) => transaction.type == TransactionType.expense)
            .toList();
        final incoming = pair
            .where((transaction) => transaction.type == TransactionType.income)
            .toList();
        if (outgoing.length != 1 || incoming.length != 1) {
          throw const ValidationException(
            'The transfer pair is inconsistent and cannot be safely deleted.',
          );
        }
        final outTransaction = outgoing.single;
        final inTransaction = incoming.single;
        if (outTransaction.amountCentavos != inTransaction.amountCentavos ||
            outTransaction.walletId == inTransaction.walletId) {
          throw const ValidationException(
            'The transfer pair is inconsistent and cannot be safely deleted.',
          );
        }

        final sourceWallet =
            await _walletDao.getWalletById(txn, outTransaction.walletId);
        final destinationWallet =
            await _walletDao.getWalletById(txn, inTransaction.walletId);
        if (sourceWallet == null ||
            destinationWallet == null ||
            sourceWallet.userId != userId ||
            destinationWallet.userId != userId) {
          throw const ValidationException(
            'A transfer wallet could not be found for this account.',
          );
        }

        final amount = outTransaction.amountCentavos;
        await _walletDao.updateBalances(
          txn,
          walletId: sourceWallet.id,
          balanceCentavos: sourceWallet.balanceCentavos + amount,
          totalReceivedCentavos: sourceWallet.totalReceivedCentavos,
          totalSpentCentavos: sourceWallet.totalSpentCentavos - amount,
          updatedAt: nowIso,
        );
        await _walletDao.updateBalances(
          txn,
          walletId: destinationWallet.id,
          balanceCentavos: destinationWallet.balanceCentavos - amount,
          totalReceivedCentavos:
              destinationWallet.totalReceivedCentavos - amount,
          totalSpentCentavos: destinationWallet.totalSpentCentavos,
          updatedAt: nowIso,
        );

        for (final transaction in pair) {
          await _transactionDao.softDeleteTransaction(
            txn,
            id: transaction.id,
            deletedAt: nowIso,
          );
        }

        await _syncQueueDao.enqueue(
          txn,
          SyncMutationModel(
            id: UuidGenerator.v4(),
            entityType: SyncEntityType.transferPair,
            entityId: target.transferGroupId!,
            operation: SyncOperation.delete,
            payloadJson: jsonEncode({
              'transfer_group_id': target.transferGroupId,
              'out_transaction_id': outTransaction.id,
              'out_base_version': outTransaction.version,
              'in_transaction_id': inTransaction.id,
              'in_base_version': inTransaction.version,
            }),
            baseVersion: outTransaction.version,
            createdAt: nowIso,
          ),
        );
        return;
      }

      final wallet = await _walletDao.getWalletById(txn, target.walletId);
      if (wallet == null || wallet.userId != userId) {
        throw const ValidationException('Transaction wallet is unavailable.');
      }
      if (target.type == TransactionType.income) {
        final nextBal = wallet.balanceCentavos - target.amountCentavos;
        await _walletDao.updateBalances(
          txn,
          walletId: wallet.id,
          balanceCentavos: nextBal,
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
          totalSpentCentavos: wallet.totalSpentCentavos - target.amountCentavos,
          updatedAt: nowIso,
        );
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

  Future<TransferExecutionResult> transferFunds({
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
      throw const ValidationException(
        'A transfer requires two different wallets and a positive amount.',
      );
    }

    final db = _dbManager.database;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final groupId = (transferGroupId != null && transferGroupId.isNotEmpty)
        ? transferGroupId
        : UuidGenerator.v4();
    final resolvedOutId =
        (outTxId != null && outTxId.isNotEmpty) ? outTxId : UuidGenerator.v4();
    final resolvedInId =
        (inTxId != null && inTxId.isNotEmpty) ? inTxId : UuidGenerator.v4();
    late TransferExecutionResult result;

    await db.transaction((txn) async {
      final existingPair = await _transactionDao.getByTransferGroupId(
        txn,
        userId: userId,
        transferGroupId: groupId,
      );
      if (existingPair.isNotEmpty) {
        final outgoing = existingPair
            .where((transaction) => transaction.type == TransactionType.expense)
            .toList();
        final incoming = existingPair
            .where((transaction) => transaction.type == TransactionType.income)
            .toList();
        if (existingPair.length != 2 ||
            outgoing.length != 1 ||
            incoming.length != 1 ||
            existingPair.any((transaction) => transaction.deletedAt != null) ||
            outgoing.single.id != resolvedOutId ||
            incoming.single.id != resolvedInId ||
            outgoing.single.walletId != fromWalletId ||
            incoming.single.walletId != toWalletId ||
            outgoing.single.amountCentavos != amountCentavos ||
            incoming.single.amountCentavos != amountCentavos) {
          throw const ValidationException(
            'This transfer identifier is already in use.',
          );
        }
        result = TransferExecutionResult(
          outTransaction: outgoing.single,
          inTransaction: incoming.single,
        );
        return;
      }

      final existingOut = await _transactionDao.getById(txn, resolvedOutId);
      final existingIn = await _transactionDao.getById(txn, resolvedInId);
      if (existingOut != null || existingIn != null) {
        throw const ValidationException(
          'A transfer transaction identifier is already in use.',
        );
      }

      final source = await _walletDao.getWalletById(txn, fromWalletId);
      final dest = await _walletDao.getWalletById(txn, toWalletId);
      if (source == null ||
          dest == null ||
          source.deletedAt != null ||
          dest.deletedAt != null ||
          source.userId != userId ||
          dest.userId != userId) {
        throw const ValidationException(
          'Selected transfer wallet is unavailable.',
        );
      }
      if (source.balanceCentavos < amountCentavos) {
        throw const ValidationException('Insufficient wallet balance.');
      }

      final transferCat = await _categoryRepository.ensureCategory(
        txn,
        userId: userId,
        name: 'Transfer',
        kind: 'transfer',
        iconKey: 'swap_horiz',
        isSystem: true,
      );

      final cleanNote =
          (note?.trim().isNotEmpty ?? false) ? note!.trim() : null;

      final outTx = TransactionModel(
        id: resolvedOutId,
        userId: userId,
        title: 'Transfer to ${dest.shortName}',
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

      result =
          TransferExecutionResult(outTransaction: outTx, inTransaction: inTx);
    });

    return result;
  }
}
