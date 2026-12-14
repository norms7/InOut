enum LocalSyncStatus { pending, synced, failed }

enum SyncEntityType {
  profile,
  userSettings,
  wallet,
  category,
  budget,
  transaction,
  transferPair,
}

enum SyncOperation { upsert, delete, transfer }

enum SyncQueueItemStatus { queued, inFlight, failedPermanent }

class SyncMutationModel {
  final String id; // client_mutation_id (UUIDv4)
  final SyncEntityType entityType;
  final String entityId;
  final SyncOperation operation;
  final String payloadJson;
  final int baseVersion;
  final int retryCount;
  final String? nextRetryAt;
  final String? lastError;
  final SyncQueueItemStatus status;
  final String createdAt;

  const SyncMutationModel({
    required this.id,
    required this.entityType,
    required this.entityId,
    required this.operation,
    required this.payloadJson,
    this.baseVersion = 1,
    this.retryCount = 0,
    this.nextRetryAt,
    this.lastError,
    this.status = SyncQueueItemStatus.queued,
    required this.createdAt,
  });

  static String entityTypeToSql(SyncEntityType t) => switch (t) {
        SyncEntityType.profile => 'profile',
        SyncEntityType.userSettings => 'user_settings',
        SyncEntityType.wallet => 'wallet',
        SyncEntityType.category => 'category',
        SyncEntityType.budget => 'budget',
        SyncEntityType.transaction => 'transaction',
        SyncEntityType.transferPair => 'transfer_pair',
      };

  static SyncEntityType entityTypeFromSql(String raw) => switch (raw) {
        'profile' => SyncEntityType.profile,
        'user_settings' => SyncEntityType.userSettings,
        'wallet' => SyncEntityType.wallet,
        'category' => SyncEntityType.category,
        'budget' => SyncEntityType.budget,
        'transaction' => SyncEntityType.transaction,
        'transfer_pair' => SyncEntityType.transferPair,
        _ => SyncEntityType.transaction,
      };

  static String operationToSql(SyncOperation op) => switch (op) {
        SyncOperation.upsert => 'UPSERT',
        SyncOperation.delete => 'DELETE',
        SyncOperation.transfer => 'TRANSFER',
      };

  static SyncOperation operationFromSql(String raw) => switch (raw) {
        'UPSERT' => SyncOperation.upsert,
        'DELETE' => SyncOperation.delete,
        'TRANSFER' => SyncOperation.transfer,
        _ => SyncOperation.upsert,
      };

  static String statusToSql(SyncQueueItemStatus s) => switch (s) {
        SyncQueueItemStatus.queued => 'queued',
        SyncQueueItemStatus.inFlight => 'in_flight',
        SyncQueueItemStatus.failedPermanent => 'failed_permanent',
      };

  static SyncQueueItemStatus statusFromSql(String raw) => switch (raw) {
        'queued' => SyncQueueItemStatus.queued,
        'in_flight' => SyncQueueItemStatus.inFlight,
        'failed_permanent' => SyncQueueItemStatus.failedPermanent,
        _ => SyncQueueItemStatus.queued,
      };

  Map<String, Object?> toSql() => {
        'id': id,
        'entity_type': entityTypeToSql(entityType),
        'entity_id': entityId,
        'operation': operationToSql(operation),
        'payload_json': payloadJson,
        'base_version': baseVersion,
        'retry_count': retryCount,
        'next_retry_at': nextRetryAt,
        'last_error': lastError,
        'status': statusToSql(status),
        'created_at': createdAt,
      };

  factory SyncMutationModel.fromSql(Map<String, Object?> row) {
    return SyncMutationModel(
      id: row['id'] as String,
      entityType: entityTypeFromSql(row['entity_type'] as String),
      entityId: row['entity_id'] as String,
      operation: operationFromSql(row['operation'] as String),
      payloadJson: row['payload_json'] as String,
      baseVersion: (row['base_version'] as int?) ?? 1,
      retryCount: (row['retry_count'] as int?) ?? 0,
      nextRetryAt: row['next_retry_at'] as String?,
      lastError: row['last_error'] as String?,
      status: statusFromSql((row['status'] as String?) ?? 'queued'),
      createdAt: row['created_at'] as String,
    );
  }
}
