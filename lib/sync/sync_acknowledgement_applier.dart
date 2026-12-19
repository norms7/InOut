import 'dart:convert';

import 'package:sqflite_sqlcipher/sqflite.dart';

import '../data_sources/local/daos/sync_queue_dao.dart';
import '../models/sync_mutation_model.dart';

class SyncAcknowledgementResult {
  final int pushedCount;
  final bool hadConflicts;
  final bool hadRejectedMutations;

  const SyncAcknowledgementResult({
    required this.pushedCount,
    required this.hadConflicts,
    required this.hadRejectedMutations,
  });
}

class SyncAcknowledgementApplier {
  final SyncQueueDao _syncQueueDao;

  const SyncAcknowledgementApplier(this._syncQueueDao);

  Future<SyncAcknowledgementResult> apply(
    DatabaseExecutor txn, {
    required List<SyncMutationModel> mutations,
    required Map<String, Map<String, dynamic>> acknowledgements,
  }) async {
    var pushedCount = 0;
    var hadConflicts = false;
    var hadRejectedMutations = false;

    for (final item in mutations) {
      final acknowledgement = acknowledgements[item.id]!;
      final status = acknowledgement['status'] as String;
      if (status == 'applied' || status == 'already_applied') {
        await _syncQueueDao.deleteCompleted(txn, item.id);
        await _markLocalEntitySynced(txn, item);
        pushedCount++;
        continue;
      }

      final conflict = status == 'conflict';
      final errorMessage = conflict
          ? 'This transaction changed on another device. Both versions were preserved.'
          : 'This transaction could not sync because wallet funds are no longer sufficient. It remains saved on this device.';
      await _syncQueueDao.scheduleRetry(
        txn,
        id: item.id,
        retryCount: item.retryCount,
        nextRetryAt: null,
        lastError: errorMessage,
        permanentFailure: true,
      );
      if (conflict) {
        final remoteRecord = acknowledgement['server_transaction'];
        final remoteVersion = acknowledgement['server_version'];
        if (remoteRecord is! Map || remoteVersion is! num) {
          throw const FormatException(
            'Conflict acknowledgement omitted the remote transaction.',
          );
        }
        await _syncQueueDao.saveConflict(
          txn,
          mutation: item,
          remotePayloadJson: jsonEncode(remoteRecord),
          remoteVersion: remoteVersion.toInt(),
          detectedAt: DateTime.now().toUtc().toIso8601String(),
        );
        hadConflicts = true;
      } else {
        hadRejectedMutations = true;
      }
    }

    return SyncAcknowledgementResult(
      pushedCount: pushedCount,
      hadConflicts: hadConflicts,
      hadRejectedMutations: hadRejectedMutations,
    );
  }

  Future<void> _markLocalEntitySynced(
    DatabaseExecutor txn,
    SyncMutationModel item,
  ) async {
    final pendingMutations = await txn.query(
      'sync_queue',
      columns: ['id'],
      where:
          "entity_type = ? AND entity_id = ? AND status IN ('queued', 'in_flight')",
      whereArgs: [
        SyncMutationModel.entityTypeToSql(item.entityType),
        item.entityId,
      ],
      limit: 1,
    );
    if (pendingMutations.isNotEmpty) return;

    final table = switch (item.entityType) {
      SyncEntityType.profile => 'profiles',
      SyncEntityType.userSettings => 'user_settings',
      SyncEntityType.wallet => 'wallets',
      SyncEntityType.category => 'categories',
      SyncEntityType.budget => 'budgets',
      SyncEntityType.transaction => 'transactions',
      SyncEntityType.transferPair => 'transactions',
    };
    final idCol = switch (item.entityType) {
      SyncEntityType.userSettings => 'user_id',
      SyncEntityType.transferPair => 'transfer_group_id',
      _ => 'id',
    };
    final values = <String, Object?>{'sync_status': 'synced'};
    if (item.entityType == SyncEntityType.transaction) {
      values['version'] = item.baseVersion + 1;
    }
    await txn.update(
      table,
      values,
      where: '$idCol = ?',
      whereArgs: [item.entityId],
    );
  }
}
