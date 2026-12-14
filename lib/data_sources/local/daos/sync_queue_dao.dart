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
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<SyncMutationModel>> getDueItems(
    DatabaseExecutor db, {
    required String nowIsoUtc,
    int limit = 50,
  }) async {
    final rows = await db.query(
      'sync_queue',
      where: "status = 'queued' AND (next_retry_at IS NULL OR next_retry_at <= ?)",
      whereArgs: [nowIsoUtc],
      orderBy: 'created_at ASC',
      limit: limit,
    );
    return rows.map(SyncMutationModel.fromSql).toList();
  }

  Future<int> countPending(DatabaseExecutor db) async {
    final rows = await db.rawQuery(
      "SELECT COUNT(*) AS cnt FROM sync_queue WHERE status != 'failed_permanent'",
    );
    return (rows.first['cnt'] as int?) ?? 0;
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
