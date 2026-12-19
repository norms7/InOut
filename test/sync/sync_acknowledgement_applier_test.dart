import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:inout_finance/data_sources/local/daos/sync_queue_dao.dart';
import 'package:inout_finance/models/sync_mutation_model.dart';
import 'package:inout_finance/sync/sync_acknowledgement_applier.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';

import '../support/sqlite_test_database.dart';

void main() {
  late Directory directory;
  late Database database;
  late SyncQueueDao queue;
  late SyncAcknowledgementApplier applier;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('inout-ack-');
    database = await SqliteTestDatabase.open(
      '${directory.path}${Platform.pathSeparator}acknowledgements.db',
    );
    queue = SyncQueueDao();
    applier = SyncAcknowledgementApplier(queue);
    await SqliteTestDatabase.seedUser(database, 'user-a');
    await SqliteTestDatabase.seedWallet(
      database,
      walletId: 'wallet-a',
      userId: 'user-a',
      balanceCentavos: 1000,
    );
    await database.insert('categories', {
      'id': 'category-a',
      'user_id': 'user-a',
      'name': 'Food',
      'kind': 'expense',
      'icon_key': 'food',
      'created_at': '2026-01-01T00:00:00Z',
      'updated_at': '2026-01-01T00:00:00Z',
    });
    await database.insert('transactions', {
      'id': 'transaction-a',
      'user_id': 'user-a',
      'wallet_id': 'wallet-a',
      'category_id': 'category-a',
      'title': 'Lunch',
      'amount_centavos': 250,
      'type': 'expense',
      'tx_date': '2026-01-01',
      'time_label': '12:00 PM',
      'occurred_at': '2026-01-01T12:00:00Z',
      'created_at': '2026-01-01T12:00:00Z',
      'updated_at': '2026-01-01T12:00:00Z',
      'sync_status': 'pending',
      'version': 2,
    });
  });

  tearDown(() async {
    if (database.isOpen) await database.close();
    await directory.delete(recursive: true);
  });

  test('only marks the transaction synced after the last mutation is applied',
      () async {
    const first = SyncMutationModel(
      id: 'mutation-first',
      entityType: SyncEntityType.transaction,
      entityId: 'transaction-a',
      operation: SyncOperation.upsert,
      payloadJson: '{"title":"Lunch"}',
      baseVersion: 2,
      status: SyncQueueItemStatus.inFlight,
      createdAt: '2026-01-01T00:00:00Z',
    );
    const second = SyncMutationModel(
      id: 'mutation-second',
      entityType: SyncEntityType.transaction,
      entityId: 'transaction-a',
      operation: SyncOperation.upsert,
      payloadJson: '{"title":"Lunch edited"}',
      baseVersion: 3,
      createdAt: '2026-01-02T00:00:00Z',
    );
    await queue.enqueue(database, first);
    await queue.enqueue(database, second);

    final firstResult = await database.transaction(
      (txn) => applier.apply(
        txn,
        mutations: [first],
        acknowledgements: {
          first.id: {'client_mutation_id': first.id, 'status': 'applied'},
        },
      ),
    );
    var transaction = (await database.query('transactions')).single;
    expect(firstResult.pushedCount, 1);
    expect(transaction['sync_status'], 'pending');
    expect(transaction['version'], 2);
    expect(await queue.getMutation(database, second.id), isNotNull);

    await queue.markInFlight(database, [second.id]);
    final secondResult = await database.transaction(
      (txn) => applier.apply(
        txn,
        mutations: [second],
        acknowledgements: {
          second.id: {
            'client_mutation_id': second.id,
            'status': 'already_applied',
          },
        },
      ),
    );
    transaction = (await database.query('transactions')).single;
    expect(secondResult.pushedCount, 1);
    expect(transaction['sync_status'], 'synced');
    expect(transaction['version'], 4);
    expect(await queue.countPending(database), 0);
  });

  test('conflict acknowledgement keeps the mutation and both snapshots',
      () async {
    const mutation = SyncMutationModel(
      id: 'mutation-conflict',
      entityType: SyncEntityType.transaction,
      entityId: 'transaction-a',
      operation: SyncOperation.upsert,
      payloadJson: '{"title":"Local"}',
      baseVersion: 2,
      status: SyncQueueItemStatus.inFlight,
      createdAt: '2026-01-01T00:00:00Z',
    );
    await queue.enqueue(database, mutation);

    final result = await database.transaction(
      (txn) => applier.apply(
        txn,
        mutations: [mutation],
        acknowledgements: {
          mutation.id: {
            'client_mutation_id': mutation.id,
            'status': 'conflict',
            'server_version': 3,
            'server_transaction': {'id': 'transaction-a', 'title': 'Remote'},
          },
        },
      ),
    );
    final storedMutation = await queue.getMutation(database, mutation.id);
    final conflict = (await database.query('sync_conflicts')).single;
    final transaction = (await database.query('transactions')).single;

    expect(result.hadConflicts, isTrue);
    expect(storedMutation!.status, SyncQueueItemStatus.failedPermanent);
    expect(conflict['local_payload_json'], mutation.payloadJson);
    expect(conflict['remote_version'], 3);
    expect(transaction['sync_status'], 'pending');
  });

  test('insufficient-balance rejection preserves the local transaction',
      () async {
    const mutation = SyncMutationModel(
      id: 'mutation-rejected',
      entityType: SyncEntityType.transaction,
      entityId: 'transaction-a',
      operation: SyncOperation.upsert,
      payloadJson: '{"title":"Lunch"}',
      baseVersion: 2,
      status: SyncQueueItemStatus.inFlight,
      createdAt: '2026-01-01T00:00:00Z',
    );
    await queue.enqueue(database, mutation);

    final result = await database.transaction(
      (txn) => applier.apply(
        txn,
        mutations: [mutation],
        acknowledgements: {
          mutation.id: {
            'client_mutation_id': mutation.id,
            'status': 'insufficient_balance',
          },
        },
      ),
    );
    final storedMutation = await queue.getMutation(database, mutation.id);
    final transaction = (await database.query('transactions')).single;

    expect(result.hadRejectedMutations, isTrue);
    expect(storedMutation!.status, SyncQueueItemStatus.failedPermanent);
    expect(transaction['title'], 'Lunch');
    expect(transaction['sync_status'], 'pending');
  });
}
