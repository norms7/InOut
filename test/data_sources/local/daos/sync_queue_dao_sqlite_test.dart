import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:inout_finance/data_sources/local/daos/sync_queue_dao.dart';
import 'package:inout_finance/models/sync_mutation_model.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';

import '../../../support/sqlite_test_database.dart';

void main() {
  late Directory directory;
  late Database database;
  late SyncQueueDao queue;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('inout-sync-');
    database = await SqliteTestDatabase.open(
      '${directory.path}${Platform.pathSeparator}recovery.db',
    );
    queue = SyncQueueDao();
    await SqliteTestDatabase.seedUser(database, 'user-a');
    await SqliteTestDatabase.seedWallet(
      database,
      walletId: 'wallet-a',
      userId: 'user-a',
      balanceCentavos: 2500,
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
  });

  tearDown(() async {
    if (database.isOpen) await database.close();
    await directory.delete(recursive: true);
  });

  test('recovers in-flight outbox and transaction after close and reopen',
      () async {
    const mutation = SyncMutationModel(
      id: 'mutation-a',
      entityType: SyncEntityType.transaction,
      entityId: 'transaction-a',
      operation: SyncOperation.upsert,
      payloadJson: '{"amount_centavos":250}',
      baseVersion: 0,
      createdAt: '2026-01-01T00:00:00Z',
    );

    await database.transaction((txn) async {
      await txn.insert('transactions', {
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
      });
      await queue.enqueue(txn, mutation);
    });
    await queue.markInFlight(database, [mutation.id]);
    await database.close();

    database = await SqliteTestDatabase.open(
      '${directory.path}${Platform.pathSeparator}recovery.db',
    );

    expect(await queue.recoverInFlight(database), 1);
    final due = await queue.getDueItems(
      database,
      nowIsoUtc: '2026-01-02T00:00:00Z',
    );
    final transaction = await database.query(
      'transactions',
      where: 'id = ?',
      whereArgs: ['transaction-a'],
    );

    expect(due, hasLength(1));
    expect(due.single.id, mutation.id);
    expect(due.single.payloadJson, mutation.payloadJson);
    expect(transaction, hasLength(1));
    expect(transaction.single['amount_centavos'], 250);
  });

  test('keeps retry delay and stable mutation ID across database reopen',
      () async {
    const mutation = SyncMutationModel(
      id: 'mutation-timeout',
      entityType: SyncEntityType.transaction,
      entityId: 'transaction-timeout',
      operation: SyncOperation.upsert,
      payloadJson: '{"amount_centavos":101}',
      createdAt: '2026-01-01T00:00:00Z',
    );
    await queue.enqueue(database, mutation);
    await queue.markInFlight(database, [mutation.id]);
    await queue.scheduleRetry(
      database,
      id: mutation.id,
      retryCount: 1,
      nextRetryAt: '2099-01-01T00:00:00Z',
      lastError: 'Request timed out.',
    );
    await database.close();

    database = await SqliteTestDatabase.open(
      '${directory.path}${Platform.pathSeparator}recovery.db',
    );

    expect(
      await queue.getDueItems(
        database,
        nowIsoUtc: '2098-12-31T23:59:59Z',
      ),
      isEmpty,
    );
    final due = await queue.getDueItems(
      database,
      nowIsoUtc: '2099-01-01T00:00:00Z',
    );
    expect(due, hasLength(1));
    expect(due.single.id, mutation.id);
    expect(due.single.retryCount, 1);
    expect(due.single.payloadJson, mutation.payloadJson);
  });

  test('duplicate mutation ID cannot replace outbox data or cascade conflicts',
      () async {
    const original = SyncMutationModel(
      id: 'mutation-duplicate',
      entityType: SyncEntityType.transaction,
      entityId: 'transaction-original',
      operation: SyncOperation.upsert,
      payloadJson: '{"amount_centavos":100}',
      createdAt: '2026-01-01T00:00:00Z',
    );
    const duplicate = SyncMutationModel(
      id: 'mutation-duplicate',
      entityType: SyncEntityType.transaction,
      entityId: 'transaction-replacement',
      operation: SyncOperation.delete,
      payloadJson: '{"transaction_id":"transaction-replacement"}',
      createdAt: '2026-01-02T00:00:00Z',
    );

    await queue.enqueue(database, original);
    await queue.saveConflict(
      database,
      mutation: original,
      remotePayloadJson: '{"amount_centavos":125}',
      remoteVersion: 2,
      detectedAt: '2026-01-02T00:00:00Z',
    );
    await queue.enqueue(database, duplicate);

    final stored = await queue.getDueItems(
      database,
      nowIsoUtc: '2026-01-03T00:00:00Z',
    );
    final conflicts = await database.query(
      'sync_conflicts',
      where: 'client_mutation_id = ?',
      whereArgs: [original.id],
    );
    expect(stored, hasLength(1));
    expect(stored.single.entityId, original.entityId);
    expect(stored.single.payloadJson, original.payloadJson);
    expect(conflicts, hasLength(1));
    expect(conflicts.single['remote_payload_json'], '{"amount_centavos":125}');
  });
}
