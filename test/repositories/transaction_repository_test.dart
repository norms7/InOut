import 'dart:io';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:inout_finance/core/errors/app_exception.dart';
import 'package:inout_finance/data_sources/local/daos/category_dao.dart';
import 'package:inout_finance/data_sources/local/daos/sync_queue_dao.dart';
import 'package:inout_finance/data_sources/local/daos/transaction_dao.dart';
import 'package:inout_finance/data_sources/local/daos/wallet_dao.dart';
import 'package:inout_finance/models/sync_mutation_model.dart';
import 'package:inout_finance/models/transaction_model.dart';
import 'package:inout_finance/repositories/category_repository.dart';
import 'package:inout_finance/repositories/transaction_repository.dart';
import 'package:inout_finance/repositories/wallet_repository.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';

import '../support/sqlite_test_database.dart';

void main() {
  late Directory directory;
  late Database database;
  late TestLocalDatabaseManager dbManager;
  late SyncQueueDao syncQueueDao;
  late TransactionRepository transactionRepository;
  late WalletRepository walletRepository;

  Future<void> seedTransferPair({
    int amountCentavos = 300,
    int outgoingVersion = 4,
    int incomingVersion = 6,
    bool incomingDeleted = false,
  }) async {
    await database.insert('categories', {
      'id': 'transfer-category',
      'user_id': 'user-a',
      'name': 'Transfer',
      'kind': 'transfer',
      'icon_key': 'swap_horiz',
      'is_system': 1,
      'created_at': '2026-01-01T00:00:00Z',
      'updated_at': '2026-01-01T00:00:00Z',
    });
    await database.insert('transactions', {
      'id': 'transfer-out',
      'user_id': 'user-a',
      'wallet_id': 'wallet-source',
      'category_id': 'transfer-category',
      'title': 'Transfer to wallet-destination',
      'amount_centavos': amountCentavos,
      'type': 'expense',
      'tx_date': '2026-01-01',
      'time_label': '12:00 PM',
      'occurred_at': '2026-01-01T12:00:00Z',
      'transfer_group_id': 'transfer-group',
      'created_at': '2026-01-01T12:00:00Z',
      'updated_at': '2026-01-01T12:00:00Z',
      'version': outgoingVersion,
    });
    await database.insert('transactions', {
      'id': 'transfer-in',
      'user_id': 'user-a',
      'wallet_id': 'wallet-destination',
      'category_id': 'transfer-category',
      'title': 'Transfer from wallet-source',
      'amount_centavos': amountCentavos,
      'type': 'income',
      'tx_date': '2026-01-01',
      'time_label': '12:00 PM',
      'occurred_at': '2026-01-01T12:00:00Z',
      'transfer_group_id': 'transfer-group',
      'created_at': '2026-01-01T12:00:00Z',
      'updated_at': '2026-01-01T12:00:00Z',
      'deleted_at': incomingDeleted ? '2026-01-02T00:00:00Z' : null,
      'version': incomingVersion,
    });
  }

  Future<void> seedTransferDeleteConflict({
    int remoteOutVersion = 5,
    int remoteInVersion = 8,
    bool remoteDeleted = false,
    int remoteLegCount = 2,
  }) async {
    const now = '2026-01-03T00:00:00Z';
    await seedTransferPair();
    final localRows = await database.query(
      'transactions',
      where: 'transfer_group_id = ?',
      whereArgs: ['transfer-group'],
    );
    await database.update(
      'transactions',
      {'deleted_at': now, 'sync_status': 'pending'},
      where: 'transfer_group_id = ?',
      whereArgs: ['transfer-group'],
    );
    await WalletDao().updateBalances(
      database,
      walletId: 'wallet-source',
      balanceCentavos: 1000,
      totalReceivedCentavos: 0,
      totalSpentCentavos: 0,
      updatedAt: now,
    );
    await WalletDao().updateBalances(
      database,
      walletId: 'wallet-destination',
      balanceCentavos: 200,
      totalReceivedCentavos: 0,
      totalSpentCentavos: 0,
      updatedAt: now,
    );

    final remoteRows = localRows.take(remoteLegCount).map((row) {
      final isOutgoing = row['type'] == 'expense';
      return {
        'id': row['id'],
        'user_id': row['user_id'],
        'wallet_id': row['wallet_id'],
        'category_id': row['category_id'],
        'title': row['title'],
        'amount_centavos': row['amount_centavos'],
        'type': row['type'],
        'tx_date': row['tx_date'],
        'time_label': row['time_label'],
        'occurred_at': row['occurred_at'],
        'notes': row['notes'],
        'transfer_group_id': row['transfer_group_id'],
        'created_at': row['created_at'],
        'updated_at': now,
        'deleted_at': remoteDeleted ? now : null,
        'version': isOutgoing ? remoteOutVersion : remoteInVersion,
      };
    }).toList();
    final payload = jsonEncode({
      'transfer_group_id': 'transfer-group',
      'out_transaction_id': 'transfer-out',
      'out_base_version': 4,
      'in_transaction_id': 'transfer-in',
      'in_base_version': 6,
    });
    await database.insert('sync_queue', {
      'id': 'transfer-delete-mutation',
      'entity_type': 'transfer_pair',
      'entity_id': 'transfer-group',
      'operation': 'DELETE',
      'payload_json': payload,
      'base_version': 6,
      'retry_count': 1,
      'status': 'failed_permanent',
      'created_at': now,
    });
    await database.insert('sync_conflicts', {
      'client_mutation_id': 'transfer-delete-mutation',
      'entity_type': 'transfer_pair',
      'entity_id': 'transfer-group',
      'local_payload_json': payload,
      'remote_payload_json': jsonEncode({
        'transfer_group_id': 'transfer-group',
        'transactions': remoteRows,
      }),
      'remote_version': remoteOutVersion > remoteInVersion
          ? remoteOutVersion
          : remoteInVersion,
      'created_at': now,
      'status': 'open',
    });
  }

  Future<void> seedTransactionConflict({
    String transactionId = 'conflicted-transaction',
    String mutationId = 'conflicted-mutation',
    int localAmountCentavos = 100,
    String localType = 'expense',
    int remoteAmountCentavos = 150,
    String remoteType = 'expense',
    String? remoteWalletId,
    bool remoteDeleted = false,
    String? transferGroupId,
    String operation = 'UPSERT',
    bool seedLocalTransaction = true,
  }) async {
    const now = '2026-01-02T00:00:00Z';
    if (seedLocalTransaction) {
      await database.insert('transactions', {
        'id': transactionId,
        'user_id': 'user-a',
        'wallet_id': 'wallet-source',
        'category_id': 'food-category',
        'title': 'Local transaction',
        'amount_centavos': localAmountCentavos,
        'type': localType,
        'tx_date': '2026-01-01',
        'time_label': '12:00 PM',
        'occurred_at': '2026-01-01T12:00:00Z',
        'transfer_group_id': transferGroupId,
        'created_at': now,
        'updated_at': now,
        'sync_status': 'pending',
        'version': 1,
      });
    }
    final localPayload = jsonEncode({
      'id': transactionId,
      'wallet_id': 'wallet-source',
      'category_id': 'food-category',
      'title': 'Local transaction',
      'amount_centavos': localAmountCentavos,
      'type': localType,
      'tx_date': '2026-01-01',
      'time_label': '12:00 PM',
      'occurred_at': '2026-01-01T12:00:00Z',
    });
    await database.insert('sync_queue', {
      'id': mutationId,
      'entity_type': 'transaction',
      'entity_id': transactionId,
      'operation': operation,
      'payload_json': localPayload,
      'base_version': 1,
      'retry_count': 2,
      'status': 'failed_permanent',
      'created_at': now,
    });
    final remote = {
      'id': transactionId,
      'user_id': 'user-a',
      'wallet_id': remoteWalletId ?? 'wallet-source',
      'category_id': 'food-category',
      'title': 'Server transaction',
      'amount_centavos': remoteAmountCentavos,
      'type': remoteType,
      'tx_date': '2026-01-01',
      'time_label': '12:00 PM',
      'occurred_at': '2026-01-01T12:00:00Z',
      'transfer_group_id': transferGroupId,
      'created_at': now,
      'updated_at': now,
      'deleted_at': remoteDeleted ? now : null,
      'version': 3,
    };
    await database.insert('sync_conflicts', {
      'client_mutation_id': mutationId,
      'entity_type': 'transaction',
      'entity_id': transactionId,
      'local_payload_json': localPayload,
      'remote_payload_json': jsonEncode(remote),
      'remote_version': 3,
      'created_at': now,
      'status': 'open',
    });
    if (transferGroupId == null && localType == 'expense') {
      await WalletDao().updateBalances(
        database,
        walletId: 'wallet-source',
        balanceCentavos: 600,
        totalReceivedCentavos: 0,
        totalSpentCentavos: 400,
        updatedAt: now,
      );
    }
  }

  Future<void> seedEditableTransaction({
    int amountCentavos = 100,
    String type = 'expense',
    String walletId = 'wallet-source',
    int version = 5,
    String? notes = 'Original note',
  }) async {
    await database.insert('transactions', {
      'id': 'editable-transaction',
      'user_id': 'user-a',
      'wallet_id': walletId,
      'category_id': 'food-category',
      'title': 'Original transaction',
      'amount_centavos': amountCentavos,
      'type': type,
      'tx_date': '2026-01-01',
      'time_label': '12:00 PM',
      'occurred_at': '2026-01-01T12:00:00Z',
      'notes': notes,
      'created_at': '2026-01-01T12:00:00Z',
      'updated_at': '2026-01-01T12:00:00Z',
      'sync_status': 'synced',
      'version': version,
    });
    final wallet = await WalletDao().getWalletById(database, walletId);
    if (type == 'expense') {
      await WalletDao().updateBalances(
        database,
        walletId: walletId,
        balanceCentavos: wallet!.balanceCentavos - amountCentavos,
        totalReceivedCentavos: wallet.totalReceivedCentavos,
        totalSpentCentavos: wallet.totalSpentCentavos + amountCentavos,
        updatedAt: '2026-01-01T00:00:00Z',
      );
    } else {
      await WalletDao().updateBalances(
        database,
        walletId: walletId,
        balanceCentavos: wallet!.balanceCentavos + amountCentavos,
        totalReceivedCentavos: wallet.totalReceivedCentavos + amountCentavos,
        totalSpentCentavos: wallet.totalSpentCentavos,
        updatedAt: '2026-01-01T00:00:00Z',
      );
    }
  }

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('inout-finance-');
    database = await SqliteTestDatabase.open(
      '${directory.path}${Platform.pathSeparator}finance.db',
    );
    dbManager = TestLocalDatabaseManager(database);
    syncQueueDao = SyncQueueDao();
    await SqliteTestDatabase.seedUser(database, 'user-a');
    await SqliteTestDatabase.seedWallet(
      database,
      walletId: 'wallet-source',
      userId: 'user-a',
      balanceCentavos: 700,
      totalSpentCentavos: 300,
    );
    await SqliteTestDatabase.seedWallet(
      database,
      walletId: 'wallet-destination',
      userId: 'user-a',
      balanceCentavos: 500,
      totalReceivedCentavos: 300,
    );
    await database.insert('categories', {
      'id': 'food-category',
      'user_id': 'user-a',
      'name': 'Food',
      'kind': 'expense',
      'icon_key': 'food',
      'created_at': '2026-01-01T00:00:00Z',
      'updated_at': '2026-01-01T00:00:00Z',
    });

    final walletDao = WalletDao();
    final transactionDao = TransactionDao();
    final categoryRepository = CategoryRepository(
      dbManager: dbManager,
      categoryDao: CategoryDao(),
      syncQueueDao: syncQueueDao,
    );
    transactionRepository = TransactionRepository(
      dbManager: dbManager,
      transactionDao: transactionDao,
      walletDao: walletDao,
      syncQueueDao: syncQueueDao,
      categoryRepository: categoryRepository,
    );
    walletRepository = WalletRepository(
      dbManager: dbManager,
      walletDao: walletDao,
      syncQueueDao: syncQueueDao,
    );
  });

  tearDown(() async {
    if (database.isOpen) await database.close();
    await directory.delete(recursive: true);
  });

  test('paired transfer delete reverses both cached balances atomically',
      () async {
    await seedTransferPair();

    await transactionRepository.softDeleteTransaction(
      userId: 'user-a',
      transactionId: 'transfer-out',
    );
    await transactionRepository.softDeleteTransaction(
      userId: 'user-a',
      transactionId: 'transfer-out',
    );

    final source = await WalletDao().getWalletById(database, 'wallet-source');
    final destination =
        await WalletDao().getWalletById(database, 'wallet-destination');
    final transactions = await database.query(
      'transactions',
      where: 'transfer_group_id = ?',
      whereArgs: ['transfer-group'],
    );
    final mutations = await database.query(
      'sync_queue',
      where: 'entity_type = ? AND entity_id = ?',
      whereArgs: ['transfer_pair', 'transfer-group'],
    );

    expect(source!.balanceCentavos, 1000);
    expect(source.totalSpentCentavos, 0);
    expect(destination!.balanceCentavos, 200);
    expect(destination.totalReceivedCentavos, 0);
    expect(transactions, hasLength(2));
    expect(transactions.every((row) => row['deleted_at'] != null), isTrue);
    expect(mutations, hasLength(1));
    expect(mutations.single['operation'], 'DELETE');
    final payload = jsonDecode(mutations.single['payload_json']! as String)
        as Map<String, dynamic>;
    expect(payload['out_base_version'], 4);
    expect(payload['in_base_version'], 6);
  });

  test('refuses to delete an incomplete transfer pair without changing money',
      () async {
    await seedTransferPair(incomingDeleted: true);

    await expectLater(
      transactionRepository.softDeleteTransaction(
        userId: 'user-a',
        transactionId: 'transfer-out',
      ),
      throwsA(isA<ValidationException>()),
    );

    final source = await WalletDao().getWalletById(database, 'wallet-source');
    final transactions = await database.query(
      'transactions',
      where: 'transfer_group_id = ?',
      whereArgs: ['transfer-group'],
    );
    expect(source!.balanceCentavos, 700);
    expect(
        transactions
            .firstWhere((row) => row['id'] == 'transfer-out')['deleted_at'],
        isNull);
    expect(await database.query('sync_queue'), isEmpty);
  });

  test('wallet deletion is blocked while an active transfer leg exists',
      () async {
    await seedTransferPair();

    await expectLater(
      walletRepository.softDeleteWallet(
        userId: 'user-a',
        walletId: 'wallet-source',
      ),
      throwsA(
        isA<ValidationException>().having(
          (error) => error.code,
          'code',
          'wallet_has_transfers',
        ),
      ),
    );

    final source = await WalletDao().getWalletById(database, 'wallet-source');
    expect(source!.deletedAt, isNull);
    expect(await database.query('sync_queue'), isEmpty);
  });

  test('one-cent expense stays exact and insufficient funds are rejected',
      () async {
    final expense = await transactionRepository.addTransaction(
      userId: 'user-a',
      title: 'One cent',
      amountCentavos: 1,
      type: TransactionType.expense,
      categoryName: 'Food',
      walletId: 'wallet-source',
      date: '2026-01-01',
      timeLabel: '12:00 PM',
    );
    expect(expense.amountCentavos, 1);
    expect(
      (await WalletDao().getWalletById(database, 'wallet-source'))!
          .balanceCentavos,
      699,
    );

    await expectLater(
      transactionRepository.addTransaction(
        userId: 'user-a',
        title: 'Over balance',
        amountCentavos: 700,
        type: TransactionType.expense,
        categoryName: 'Food',
        walletId: 'wallet-source',
        date: '2026-01-01',
        timeLabel: '12:00 PM',
      ),
      throwsA(isA<ValidationException>()),
    );
    expect(
      (await WalletDao().getWalletById(database, 'wallet-source'))!
          .balanceCentavos,
      699,
    );

    await transactionRepository.softDeleteTransaction(
      userId: 'user-a',
      transactionId: expense.id,
    );
    await transactionRepository.softDeleteTransaction(
      userId: 'user-a',
      transactionId: expense.id,
    );
    expect(
      (await WalletDao().getWalletById(database, 'wallet-source'))!
          .balanceCentavos,
      700,
    );
    expect(
      (await WalletDao().getWalletById(database, 'wallet-source'))!
          .totalSpentCentavos,
      300,
    );
  });

  test('transfer creation replay with stable IDs has one financial effect',
      () async {
    final first = await transactionRepository.transferFunds(
      transferGroupId: 'transfer-replay',
      outTxId: 'transfer-replay-out',
      inTxId: 'transfer-replay-in',
      userId: 'user-a',
      fromWalletId: 'wallet-source',
      toWalletId: 'wallet-destination',
      amountCentavos: 1,
      date: '2026-01-01',
      timeLabel: '12:00 PM',
    );
    final replay = await transactionRepository.transferFunds(
      transferGroupId: 'transfer-replay',
      outTxId: 'transfer-replay-out',
      inTxId: 'transfer-replay-in',
      userId: 'user-a',
      fromWalletId: 'wallet-source',
      toWalletId: 'wallet-destination',
      amountCentavos: 1,
      date: '2026-01-01',
      timeLabel: '12:00 PM',
    );

    expect(replay.outTransaction.id, first.outTransaction.id);
    expect(replay.inTransaction.id, first.inTransaction.id);
    expect(
      (await WalletDao().getWalletById(database, 'wallet-source'))!
          .balanceCentavos,
      699,
    );
    expect(
      (await WalletDao().getWalletById(database, 'wallet-destination'))!
          .balanceCentavos,
      501,
    );
    expect(
      await database.query(
        'transactions',
        where: 'transfer_group_id = ?',
        whereArgs: ['transfer-replay'],
      ),
      hasLength(2),
    );
    expect(
      await database.query(
        'sync_queue',
        where: 'entity_type = ? AND entity_id = ?',
        whereArgs: ['transfer_pair', 'transfer-replay'],
      ),
      hasLength(1),
    );

    await expectLater(
      transactionRepository.transferFunds(
        transferGroupId: 'transfer-replay',
        outTxId: 'transfer-replay-out',
        inTxId: 'transfer-replay-in',
        userId: 'user-a',
        fromWalletId: 'wallet-source',
        toWalletId: 'wallet-destination',
        amountCentavos: 2,
        date: '2026-01-01',
        timeLabel: '12:00 PM',
      ),
      throwsA(isA<ValidationException>()),
    );
    await expectLater(
      transactionRepository.transferFunds(
        transferGroupId: 'different-group',
        outTxId: 'transfer-replay-out',
        inTxId: 'different-in',
        userId: 'user-a',
        fromWalletId: 'wallet-source',
        toWalletId: 'wallet-destination',
        amountCentavos: 1,
        date: '2026-01-01',
        timeLabel: '12:00 PM',
      ),
      throwsA(isA<ValidationException>()),
    );
    expect(
      (await WalletDao().getWalletById(database, 'wallet-source'))!
          .balanceCentavos,
      699,
    );
  });

  test('transfer rejects insufficient funds and cross-account wallets',
      () async {
    await expectLater(
      transactionRepository.transferFunds(
        userId: 'user-a',
        fromWalletId: 'wallet-source',
        toWalletId: 'wallet-destination',
        amountCentavos: 701,
        date: '2026-01-01',
        timeLabel: '12:00 PM',
      ),
      throwsA(isA<ValidationException>()),
    );
    await expectLater(
      transactionRepository.transferFunds(
        userId: 'user-b',
        fromWalletId: 'wallet-source',
        toWalletId: 'wallet-destination',
        amountCentavos: 1,
        date: '2026-01-01',
        timeLabel: '12:00 PM',
      ),
      throwsA(isA<ValidationException>()),
    );

    expect(await database.query('transactions'), isEmpty);
    expect(await database.query('sync_queue'), isEmpty);
    expect(
      (await WalletDao().getWalletById(database, 'wallet-source'))!
          .balanceCentavos,
      700,
    );
  });

  test('choosing the server version adjusts integer wallet effects atomically',
      () async {
    await seedTransactionConflict(
      remoteType: 'income',
      remoteWalletId: 'wallet-destination',
    );

    await transactionRepository.resolveConflict(
      userId: 'user-a',
      mutationId: 'conflicted-mutation',
      keepLocal: false,
    );

    final local = await TransactionDao().getById(
      database,
      'conflicted-transaction',
    );
    final wallet = await WalletDao().getWalletById(database, 'wallet-source');
    final conflict = (await database.query('sync_conflicts')).single;
    final mutation = (await database.query('sync_queue')).single;
    expect(local!.title, 'Server transaction');
    expect(local.amountCentavos, 150);
    expect(local.version, 3);
    expect(local.syncStatus.name, 'synced');
    expect(wallet!.balanceCentavos, 700);
    expect(wallet.totalSpentCentavos, 300);
    final destination =
        await WalletDao().getWalletById(database, 'wallet-destination');
    expect(destination!.balanceCentavos, 650);
    expect(destination.totalReceivedCentavos, 450);
    expect(conflict['status'], 'resolved');
    expect(mutation['status'], 'failed_permanent');
  });

  test('loads both saved transaction snapshots only for the active account',
      () async {
    await seedTransactionConflict();

    final conflicts = await transactionRepository.loadOpenConflicts('user-a');
    expect(conflicts, hasLength(1));
    expect(conflicts.single.localTransaction!.title, 'Local transaction');
    expect(conflicts.single.remoteTransaction!.title, 'Server transaction');
    expect(conflicts.single.remoteVersion, 3);

    await expectLater(
      transactionRepository.loadOpenConflicts('user-b'),
      throwsA(isA<ValidationException>()),
    );
  });

  test('keeping the local version rebases and retries the same mutation',
      () async {
    await seedTransactionConflict();

    await transactionRepository.resolveConflict(
      userId: 'user-a',
      mutationId: 'conflicted-mutation',
      keepLocal: true,
    );

    final local = await TransactionDao().getById(
      database,
      'conflicted-transaction',
    );
    final mutation = (await database.query('sync_queue')).single;
    final conflict = (await database.query('sync_conflicts')).single;
    final wallet = await WalletDao().getWalletById(database, 'wallet-source');
    expect(local!.title, 'Local transaction');
    expect(local.version, 3);
    expect(local.syncStatus.name, 'pending');
    expect(mutation['id'], 'conflicted-mutation');
    expect(mutation['base_version'], 3);
    expect(mutation['retry_count'], 0);
    expect(mutation['status'], 'queued');
    expect(conflict['status'], 'resolved');
    expect(wallet!.balanceCentavos, 600);
    expect(wallet.totalSpentCentavos, 400);
  });

  test('choosing a missing remote version reverses local money and tombstones',
      () async {
    await seedTransactionConflict(remoteDeleted: true);
    await database.update(
      'sync_conflicts',
      {'remote_payload_json': '{}', 'remote_version': 0},
    );

    await transactionRepository.resolveConflict(
      userId: 'user-a',
      mutationId: 'conflicted-mutation',
      keepLocal: false,
    );

    final local = await TransactionDao().getById(
      database,
      'conflicted-transaction',
    );
    final wallet = await WalletDao().getWalletById(database, 'wallet-source');
    expect(local!.deletedAt, isNotNull);
    expect(local.syncStatus.name, 'synced');
    expect(local.version, 0);
    expect(wallet!.balanceCentavos, 700);
    expect(wallet.totalSpentCentavos, 300);
  });

  test('choosing a remote tombstone reverses the live local effect', () async {
    await seedTransactionConflict(remoteDeleted: true);

    await transactionRepository.resolveConflict(
      userId: 'user-a',
      mutationId: 'conflicted-mutation',
      keepLocal: false,
    );

    final local = await TransactionDao().getById(
      database,
      'conflicted-transaction',
    );
    final wallet = await WalletDao().getWalletById(database, 'wallet-source');
    expect(local!.deletedAt, '2026-01-02T00:00:00Z');
    expect(local.version, 3);
    expect(local.syncStatus.name, 'synced');
    expect(wallet!.balanceCentavos, 700);
    expect(wallet.totalSpentCentavos, 300);
  });

  test('server choice that would make wallet negative leaves conflict intact',
      () async {
    await seedTransactionConflict(
      localAmountCentavos: 50,
      remoteAmountCentavos: 100,
    );
    await WalletDao().updateBalances(
      database,
      walletId: 'wallet-source',
      balanceCentavos: 20,
      totalReceivedCentavos: 0,
      totalSpentCentavos: 350,
      updatedAt: '2026-01-03T00:00:00Z',
    );

    await expectLater(
      transactionRepository.resolveConflict(
        userId: 'user-a',
        mutationId: 'conflicted-mutation',
        keepLocal: false,
      ),
      throwsA(isA<ValidationException>()),
    );

    final local = await TransactionDao().getById(
      database,
      'conflicted-transaction',
    );
    final wallet = await WalletDao().getWalletById(database, 'wallet-source');
    expect(local!.amountCentavos, 50);
    expect(local.syncStatus.name, 'pending');
    expect(wallet!.balanceCentavos, 20);
    expect(
      (await database.query('sync_conflicts')).single['status'],
      'open',
    );
  });

  test('linked transfer conflicts cannot be resolved one leg at a time',
      () async {
    await seedTransferPair();
    await seedTransactionConflict(
      transactionId: 'transfer-out',
      mutationId: 'transfer-mutation',
      localAmountCentavos: 300,
      remoteAmountCentavos: 300,
      localType: 'expense',
      transferGroupId: 'transfer-group',
      seedLocalTransaction: false,
    );

    await expectLater(
      transactionRepository.resolveConflict(
        userId: 'user-a',
        mutationId: 'transfer-mutation',
        keepLocal: true,
      ),
      throwsA(isA<ValidationException>()),
    );
    expect(
      (await database.query(
        'sync_conflicts',
        where: 'client_mutation_id = ?',
        whereArgs: ['transfer-mutation'],
      ))
          .single['status'],
      'open',
    );
  });

  test('keeps a transfer deletion by rebasing both leg versions atomically',
      () async {
    await seedTransferDeleteConflict();

    final conflicts = await transactionRepository.loadOpenConflicts('user-a');
    final conflict = conflicts.single;
    expect(conflict.isTransferPair, isTrue);
    expect(conflict.canResolve, isTrue);
    expect(conflict.localTransferTransactions, hasLength(2));
    expect(conflict.remoteTransferTransactions, hasLength(2));

    await transactionRepository.resolveConflict(
      userId: 'user-a',
      mutationId: 'transfer-delete-mutation',
      keepLocal: true,
    );

    final localPair = await TransactionDao().getByTransferGroupId(
      database,
      userId: 'user-a',
      transferGroupId: 'transfer-group',
    );
    final mutation = (await database.query('sync_queue')).single;
    final payload = jsonDecode(mutation['payload_json']! as String);
    expect(localPair, hasLength(2));
    expect(localPair.every((transaction) => transaction.deletedAt != null),
        isTrue);
    expect(
        localPair
            .every((transaction) => transaction.syncStatus.name == 'pending'),
        isTrue);
    expect(payload['out_base_version'], 5);
    expect(payload['in_base_version'], 8);
    expect(mutation['id'], 'transfer-delete-mutation');
    expect(mutation['status'], 'queued');
    expect(mutation['base_version'], 8);
    expect(
      (await database.query('sync_conflicts')).single['status'],
      'resolved',
    );
    expect(
      (await WalletDao().getWalletById(database, 'wallet-source'))!
          .balanceCentavos,
      1000,
    );
    expect(
      (await WalletDao().getWalletById(database, 'wallet-destination'))!
          .balanceCentavos,
      200,
    );
  });

  test('uses the server pair and restores both wallet effects atomically',
      () async {
    await seedTransferDeleteConflict();

    await transactionRepository.resolveConflict(
      userId: 'user-a',
      mutationId: 'transfer-delete-mutation',
      keepLocal: false,
    );

    final localPair = await TransactionDao().getByTransferGroupId(
      database,
      userId: 'user-a',
      transferGroupId: 'transfer-group',
    );
    expect(localPair, hasLength(2));
    expect(localPair.every((transaction) => transaction.deletedAt == null),
        isTrue);
    expect(
        localPair
            .every((transaction) => transaction.syncStatus.name == 'synced'),
        isTrue);
    expect(
      (await WalletDao().getWalletById(database, 'wallet-source'))!
          .balanceCentavos,
      700,
    );
    expect(
      (await WalletDao().getWalletById(database, 'wallet-source'))!
          .totalSpentCentavos,
      300,
    );
    expect(
      (await WalletDao().getWalletById(database, 'wallet-destination'))!
          .balanceCentavos,
      500,
    );
    expect(
      (await WalletDao().getWalletById(database, 'wallet-destination'))!
          .totalReceivedCentavos,
      300,
    );
    expect(
      (await database.query('sync_conflicts')).single['status'],
      'resolved',
    );
  });

  test('marks a locally deleted pair synced when server already deleted both',
      () async {
    await seedTransferDeleteConflict(remoteDeleted: true);

    final conflict =
        (await transactionRepository.loadOpenConflicts('user-a')).single;
    expect(conflict.canResolve, isTrue);
    expect(conflict.remoteTransferIsDeleted, isTrue);

    await transactionRepository.resolveConflict(
      userId: 'user-a',
      mutationId: 'transfer-delete-mutation',
      keepLocal: true,
    );

    final localPair = await TransactionDao().getByTransferGroupId(
      database,
      userId: 'user-a',
      transferGroupId: 'transfer-group',
    );
    expect(localPair.every((transaction) => transaction.deletedAt != null),
        isTrue);
    expect(
        localPair
            .every((transaction) => transaction.syncStatus.name == 'synced'),
        isTrue);
    expect(
      (await database.query('sync_queue')).single['status'],
      'failed_permanent',
    );
    expect(
      (await WalletDao().getWalletById(database, 'wallet-source'))!
          .balanceCentavos,
      1000,
    );
  });

  test('keeps incomplete remote transfer snapshots visible but unresolved',
      () async {
    await seedTransferDeleteConflict(remoteLegCount: 1);

    final conflict =
        (await transactionRepository.loadOpenConflicts('user-a')).single;
    expect(conflict.isTransferPair, isTrue);
    expect(conflict.canResolve, isFalse);
    expect(conflict.remoteTransferTransactions, isEmpty);

    await expectLater(
      transactionRepository.resolveConflict(
        userId: 'user-a',
        mutationId: 'transfer-delete-mutation',
        keepLocal: false,
      ),
      throwsA(isA<ValidationException>()),
    );
    expect(
      (await database.query('sync_conflicts')).single['status'],
      'open',
    );
    expect(
      (await WalletDao().getWalletById(database, 'wallet-source'))!
          .balanceCentavos,
      1000,
    );
  });

  test('editing changes wallet, type, amount, and outbox atomically', () async {
    await seedEditableTransaction();

    final updated = await transactionRepository.updateTransaction(
      userId: 'user-a',
      transactionId: 'editable-transaction',
      title: 'Updated income',
      amountCentavos: 250,
      type: TransactionType.income,
      categoryName: 'Income',
      walletId: 'wallet-destination',
      date: '2026-01-04',
      notes: null,
    );

    final source = await WalletDao().getWalletById(database, 'wallet-source');
    final destination =
        await WalletDao().getWalletById(database, 'wallet-destination');
    final mutationRows = await database.query(
      'sync_queue',
      where: 'entity_type = ? AND entity_id = ?',
      whereArgs: ['transaction', 'editable-transaction'],
    );
    final mutation = SyncMutationModel.fromSql(mutationRows.single);
    final payload = jsonDecode(mutation.payloadJson) as Map<String, dynamic>;
    expect(updated.type, TransactionType.income);
    expect(updated.amountCentavos, 250);
    expect(updated.walletId, 'wallet-destination');
    expect(updated.notes, isNull);
    expect(updated.version, 6);
    expect(source!.balanceCentavos, 700);
    expect(source.totalSpentCentavos, 300);
    expect(destination!.balanceCentavos, 750);
    expect(destination.totalReceivedCentavos, 550);
    expect(mutation.baseVersion, 5);
    expect(mutation.status, SyncQueueItemStatus.queued);
    expect(payload['amount_centavos'], 250);
    expect(payload['wallet_id'], 'wallet-destination');
  });

  test('rejects an edit that would overdraw without changing the ledger',
      () async {
    await seedEditableTransaction();

    await expectLater(
      transactionRepository.updateTransaction(
        userId: 'user-a',
        transactionId: 'editable-transaction',
        title: 'Too large',
        amountCentavos: 800,
        type: TransactionType.expense,
        categoryName: 'Food',
        walletId: 'wallet-source',
        date: '2026-01-01',
      ),
      throwsA(isA<ValidationException>()),
    );

    final transaction =
        await TransactionDao().getById(database, 'editable-transaction');
    final wallet = await WalletDao().getWalletById(database, 'wallet-source');
    expect(transaction!.amountCentavos, 100);
    expect(wallet!.balanceCentavos, 600);
    expect(wallet.totalSpentCentavos, 400);
    expect(await database.query('sync_queue'), isEmpty);
  });

  test('coalesces repeated offline edits into one stable outbox mutation',
      () async {
    final created = await transactionRepository.addTransaction(
      userId: 'user-a',
      title: 'Queued expense',
      amountCentavos: 1,
      type: TransactionType.expense,
      categoryName: 'Food',
      walletId: 'wallet-source',
      date: '2026-01-01',
      timeLabel: '12:00 PM',
    );
    final initialMutation = (await database.query(
      'sync_queue',
      where: 'entity_type = ? AND entity_id = ?',
      whereArgs: ['transaction', created.id],
    ))
        .single;

    await transactionRepository.updateTransaction(
      userId: 'user-a',
      transactionId: created.id,
      title: 'Changed twice',
      amountCentavos: 2,
      type: TransactionType.expense,
      categoryName: 'Food',
      walletId: 'wallet-source',
      date: '2026-01-01',
    );
    await transactionRepository.updateTransaction(
      userId: 'user-a',
      transactionId: created.id,
      title: 'Final value',
      amountCentavos: 3,
      type: TransactionType.expense,
      categoryName: 'Food',
      walletId: 'wallet-source',
      date: '2026-01-01',
    );

    final mutations = await database.query(
      'sync_queue',
      where: 'entity_type = ? AND entity_id = ?',
      whereArgs: ['transaction', created.id],
    );
    final transaction = await TransactionDao().getById(database, created.id);
    final wallet = await WalletDao().getWalletById(database, 'wallet-source');
    final mutation = SyncMutationModel.fromSql(mutations.single);
    final payload = jsonDecode(mutation.payloadJson) as Map<String, dynamic>;
    expect(mutations, hasLength(1));
    expect(mutation.id, initialMutation['id']);
    expect(mutation.baseVersion, 0);
    expect(payload['title'], 'Final value');
    expect(payload['amount_centavos'], 3);
    expect(transaction!.version, 1);
    expect(wallet!.balanceCentavos, 697);
  });

  test('blocks edits during an in-flight sync and with an open conflict',
      () async {
    final created = await transactionRepository.addTransaction(
      userId: 'user-a',
      title: 'Queued expense',
      amountCentavos: 1,
      type: TransactionType.expense,
      categoryName: 'Food',
      walletId: 'wallet-source',
      date: '2026-01-01',
      timeLabel: '12:00 PM',
    );
    await database.update(
      'sync_queue',
      {'status': 'in_flight'},
      where: 'entity_id = ?',
      whereArgs: [created.id],
    );
    await expectLater(
      transactionRepository.updateTransaction(
        userId: 'user-a',
        transactionId: created.id,
        title: 'Do not race sync',
        amountCentavos: 2,
        type: TransactionType.expense,
        categoryName: 'Food',
        walletId: 'wallet-source',
        date: '2026-01-01',
      ),
      throwsA(isA<ValidationException>()),
    );

    await seedTransactionConflict();
    await expectLater(
      transactionRepository.updateTransaction(
        userId: 'user-a',
        transactionId: 'conflicted-transaction',
        title: 'Resolve conflict first',
        amountCentavos: 2,
        type: TransactionType.expense,
        categoryName: 'Food',
        walletId: 'wallet-source',
        date: '2026-01-01',
      ),
      throwsA(isA<ValidationException>()),
    );
  });
}
