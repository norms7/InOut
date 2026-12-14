import '../models/sync_mutation_model.dart';

class ConflictResolver {
  /// Determines whether an incoming cloud record should overwrite a local row.
  /// Local rows with pending outbox mutations are NEVER blindly overwritten.
  bool shouldAcceptRemoteRecord({
    required LocalSyncStatus? localSyncStatus,
    required int? localVersion,
    required String? localUpdatedAtIso,
    required int remoteVersion,
    required String remoteUpdatedAtIso,
  }) {
    if (localSyncStatus == LocalSyncStatus.pending) {
      return false;
    }
    if (localVersion == null) {
      return true;
    }
    if (remoteVersion > localVersion) {
      return true;
    }
    if (remoteVersion == localVersion &&
        localUpdatedAtIso != null &&
        remoteUpdatedAtIso.compareTo(localUpdatedAtIso) >= 0) {
      return true;
    }
    return false;
  }
}
