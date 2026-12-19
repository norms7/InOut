import 'package:flutter_test/flutter_test.dart';
import 'package:inout_finance/data_sources/local/daos/sync_queue_dao.dart';
import 'package:inout_finance/models/sync_mutation_model.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';

class _RecordingDatabaseExecutor implements DatabaseExecutor {
  String? statement;
  List<Object?>? arguments;
  String? insertedTable;
  Map<String, Object?>? insertedValues;

  @override
  Future<int> rawUpdate(
    String sql, [
    List<Object?>? arguments,
  ]) async {
    statement = sql;
    this.arguments = arguments;
    return 2;
  }

  @override
  Future<int> insert(
    String table,
    Map<String, Object?> values, {
    String? nullColumnHack,
    ConflictAlgorithm? conflictAlgorithm,
  }) async {
    insertedTable = table;
    insertedValues = values;
    return 1;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('recovers all in-flight mutations without changing their IDs', () async {
    final db = _RecordingDatabaseExecutor();

    final recovered = await SyncQueueDao().recoverInFlight(db);

    expect(recovered, 2);
    expect(db.statement, contains("SET status = 'queued'"));
    expect(db.statement, contains('next_retry_at = NULL'));
    expect(db.statement, contains("WHERE status = 'in_flight'"));
    expect(db.arguments, isNull);
  });

  test('persists both local and remote transaction conflict snapshots',
      () async {
    final db = _RecordingDatabaseExecutor();
    const mutation = SyncMutationModel(
      id: 'mutation-id',
      entityType: SyncEntityType.transaction,
      entityId: 'transaction-id',
      operation: SyncOperation.upsert,
      payloadJson: '{"amount_centavos":1200}',
      createdAt: '2025-01-01T00:00:00Z',
    );

    await SyncQueueDao().saveConflict(
      db,
      mutation: mutation,
      remotePayloadJson: '{"amount_centavos":1500}',
      remoteVersion: 2,
      detectedAt: '2025-01-02T00:00:00Z',
    );

    expect(db.insertedTable, 'sync_conflicts');
    expect(db.insertedValues, {
      'client_mutation_id': 'mutation-id',
      'entity_type': 'transaction',
      'entity_id': 'transaction-id',
      'local_payload_json': '{"amount_centavos":1200}',
      'remote_payload_json': '{"amount_centavos":1500}',
      'remote_version': 2,
      'created_at': '2025-01-02T00:00:00Z',
      'status': 'open',
    });
  });
}
