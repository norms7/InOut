import 'package:sqflite_sqlcipher/sqflite.dart';

import '../../../models/sync_mutation_model.dart';

class SyncQueueDao {
  Future<void> enqueue(
    DatabaseExecutor db,
    SyncMutationModel mutation,
  ) async {
    await db.insert(
      'sync_queue',
      mutation.toSql(),
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  Future<List<SyncMutationModel>> getDueItems(
    DatabaseExecutor db, {
    required String nowIsoUtc,
    int limit = 50,
  }) async {
    final rows = await db.query(
      'sync_queue',
      where:
          "status = 'queued' AND (next_retry_at IS NULL OR next_retry_at <= ?)",
      whereArgs: [nowIsoUtc],
      orderBy: 'created_at ASC, rowid ASC',
      limit: limit,
    );
    return rows.map(SyncMutationModel.fromSql).toList();
  }

  Future<List<Map<String, Object?>>> getMutationsForEntity(
    DatabaseExecutor db, {
    required String entityType,
    required String entityId,
  }) {
    return db.rawQuery(
      '''
      SELECT q.*, c.status AS conflict_status
      FROM sync_queue q
      LEFT JOIN sync_conflicts c ON c.client_mutation_id = q.id
      WHERE q.entity_type = ? AND q.entity_id = ?
      ORDER BY q.created_at ASC, q.rowid ASC
      ''',
      [entityType, entityId],
    );
  }

  Future<bool> hasOpenConflictForEntity(
    DatabaseExecutor db, {
    required String entityType,
    required String entityId,
  }) async {
    final rows = await db.query(
      'sync_conflicts',
      columns: ['client_mutation_id'],
      where: 'entity_type = ? AND entity_id = ? AND status = ?',
      whereArgs: [entityType, entityId, 'open'],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Future<int> countPending(DatabaseExecutor db) async {
    final rows = await db.rawQuery(
      "SELECT COUNT(*) AS cnt FROM sync_queue WHERE status != 'failed_permanent'",
    );
    return (rows.first['cnt'] as int?) ?? 0;
  }

  Future<int> recoverInFlight(DatabaseExecutor db) {
    return db.rawUpdate(
      "UPDATE sync_queue SET status = 'queued', next_retry_at = NULL "
      "WHERE status = 'in_flight'",
    );
  }

  Future<void> markInFlight(DatabaseExecutor db, List<String> ids) async {
    if (ids.isEmpty) return;
    final placeholders = List.filled(ids.length, '?').join(', ');
    await db.rawUpdate(
      "UPDATE sync_queue SET status = 'in_flight' WHERE id IN ($placeholders)",
      ids,
    );
  }

  Future<void> deleteCompleted(DatabaseExecutor db, String id) async {
    await db.delete('sync_queue', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> scheduleRetry(
    DatabaseExecutor db, {
    required String id,
    required int retryCount,
    required String? nextRetryAt,
    required String lastError,
    bool permanentFailure = false,
  }) async {
    await db.update(
      'sync_queue',
      {
        'status': permanentFailure ? 'failed_permanent' : 'queued',
        'retry_count': retryCount,
        'next_retry_at': nextRetryAt,
        'last_error': lastError,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> saveConflict(
    DatabaseExecutor db, {
    required SyncMutationModel mutation,
    required String remotePayloadJson,
    required int remoteVersion,
    required String detectedAt,
  }) async {
    await db.insert(
      'sync_conflicts',
      {
        'client_mutation_id': mutation.id,
        'entity_type': SyncMutationModel.entityTypeToSql(mutation.entityType),
        'entity_id': mutation.entityId,
        'local_payload_json': mutation.payloadJson,
        'remote_payload_json': remotePayloadJson,
        'remote_version': remoteVersion,
        'created_at': detectedAt,
        'status': 'open',
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<Map<String, Object?>>> getOpenTransactionConflicts(
    DatabaseExecutor db,
  ) {
    return db.rawQuery('''
      SELECT c.*, q.operation, q.status AS mutation_status,
             q.retry_count, q.last_error
      FROM sync_conflicts c
      INNER JOIN sync_queue q ON q.id = c.client_mutation_id
      WHERE c.entity_type IN ('transaction', 'transfer_pair')
        AND c.status = 'open'
      ORDER BY c.created_at ASC
    ''');
  }

  Future<Map<String, Object?>?> getConflict(
    DatabaseExecutor db,
    String mutationId,
  ) async {
    final rows = await db.query(
      'sync_conflicts',
      where: 'client_mutation_id = ? AND status = ?',
      whereArgs: [mutationId, 'open'],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first;
  }

  Future<SyncMutationModel?> getMutation(
    DatabaseExecutor db,
    String mutationId,
  ) async {
    final rows = await db.query(
      'sync_queue',
      where: 'id = ?',
      whereArgs: [mutationId],
      limit: 1,
    );
    return rows.isEmpty ? null : SyncMutationModel.fromSql(rows.first);
  }

  Future<void> requeueResolvedMutation(
    DatabaseExecutor db, {
    required String mutationId,
    required int baseVersion,
  }) async {
    final updated = await db.update(
      'sync_queue',
      {
        'base_version': baseVersion,
        'retry_count': 0,
        'next_retry_at': null,
        'last_error': null,
        'status': 'queued',
      },
      where: "id = ? AND status = 'failed_permanent'",
      whereArgs: [mutationId],
    );
    if (updated != 1) {
      throw StateError('The conflicted mutation is no longer available.');
    }
  }

  Future<void> requeueResolvedTransferDelete(
    DatabaseExecutor db, {
    required String mutationId,
    required String payloadJson,
    required int baseVersion,
  }) async {
    final updated = await db.update(
      'sync_queue',
      {
        'payload_json': payloadJson,
        'base_version': baseVersion,
        'retry_count': 0,
        'next_retry_at': null,
        'last_error': null,
        'status': 'queued',
      },
      where: "id = ? AND status = 'failed_permanent'",
      whereArgs: [mutationId],
    );
    if (updated != 1) {
      throw StateError('The conflicted transfer is no longer available.');
    }
  }

  Future<void> updateMutationForTransactionEdit(
    DatabaseExecutor db, {
    required String mutationId,
    required String payloadJson,
    required int baseVersion,
  }) async {
    final updated = await db.update(
      'sync_queue',
      {
        'operation': 'UPSERT',
        'payload_json': payloadJson,
        'base_version': baseVersion,
        'retry_count': 0,
        'next_retry_at': null,
        'last_error': null,
        'status': 'queued',
      },
      where: "id = ? AND status IN ('queued', 'failed_permanent')",
      whereArgs: [mutationId],
    );
    if (updated != 1) {
      throw StateError('The transaction mutation can no longer be updated.');
    }
  }

  Future<void> deleteQueuedMutation(
    DatabaseExecutor db,
    String mutationId,
  ) async {
    await db.delete(
      'sync_queue',
      where: "id = ? AND status = 'queued'",
      whereArgs: [mutationId],
    );
  }

  Future<void> resolveConflict(
    DatabaseExecutor db, {
    required String mutationId,
    required String resolution,
  }) async {
    final updated = await db.update(
      'sync_conflicts',
      {'status': 'resolved'},
      where: "client_mutation_id = ? AND status = 'open'",
      whereArgs: [mutationId],
    );
    if (updated != 1) {
      throw StateError('The transaction conflict is no longer open.');
    }
    if (resolution == 'remote') {
      await db.update(
        'sync_queue',
        {'last_error': 'Resolved using the latest server version.'},
        where: 'id = ?',
        whereArgs: [mutationId],
      );
    }
  }

  Future<String?> getMetadata(DatabaseExecutor db, String key) async {
    final rows = await db.query(
      'sync_metadata',
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  Future<void> setMetadata(
    DatabaseExecutor db, {
    required String key,
    required String value,
    required String updatedAt,
  }) async {
    await db.insert(
      'sync_metadata',
      {'key': key, 'value': value, 'updated_at': updatedAt},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }
}
