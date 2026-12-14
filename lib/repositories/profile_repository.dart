import 'dart:convert';

import '../core/utils/uuid_generator.dart';
import '../data_sources/local/daos/profile_dao.dart';
import '../data_sources/local/daos/sync_queue_dao.dart';
import '../data_sources/local/local_database_manager.dart';
import '../models/sync_mutation_model.dart';
import '../models/user_model.dart';

class ProfileRepository {
  final LocalDatabaseManager _dbManager;
  final ProfileDao _profileDao;
  final SyncQueueDao _syncQueueDao;

  ProfileRepository({
    required LocalDatabaseManager dbManager,
    required ProfileDao profileDao,
    required SyncQueueDao syncQueueDao,
  })  : _dbManager = dbManager,
        _profileDao = profileDao,
        _syncQueueDao = syncQueueDao;

  Future<UserProfileModel?> loadProfile(String userId) {
    return _profileDao.getProfile(_dbManager.database, userId);
  }

  Future<UserSettingsModel?> loadSettings(
    String userId, {
    bool biometricEnabled = true,
    bool pinEnabled = true,
  }) {
    return _profileDao.getSettings(
      _dbManager.database,
      userId,
      biometricEnabled: biometricEnabled,
      pinEnabled: pinEnabled,
    );
  }

  Future<UserProfileModel> updateProfile(UserProfileModel profile) async {
    final db = _dbManager.database;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final updated = profile.copyWith(
      updatedAt: nowIso,
      syncStatus: LocalSyncStatus.pending,
      version: profile.version + 1,
    );

    await db.transaction((txn) async {
      await _profileDao.upsertProfile(txn, updated);
      await _syncQueueDao.enqueue(
        txn,
        SyncMutationModel(
          id: UuidGenerator.v4(),
          entityType: SyncEntityType.profile,
          entityId: updated.id,
          operation: SyncOperation.upsert,
          payloadJson: jsonEncode(updated.toRemotePayload()),
          baseVersion: profile.version,
          createdAt: nowIso,
        ),
      );
    });

    return updated;
  }

  Future<UserSettingsModel> updateSettings(UserSettingsModel settings) async {
    final db = _dbManager.database;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final updated = settings.copyWith(
      updatedAt: nowIso,
      syncStatus: LocalSyncStatus.pending,
      version: settings.version + 1,
    );

    await db.transaction((txn) async {
      await _profileDao.upsertSettings(txn, updated);
      await _syncQueueDao.enqueue(
        txn,
        SyncMutationModel(
          id: UuidGenerator.v4(),
          entityType: SyncEntityType.userSettings,
          entityId: updated.userId,
          operation: SyncOperation.upsert,
          payloadJson: jsonEncode(updated.toRemotePayload()),
          baseVersion: settings.version,
          createdAt: nowIso,
        ),
      );
    });

    return updated;
  }
}
