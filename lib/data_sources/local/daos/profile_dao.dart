import 'package:sqflite_sqlcipher/sqflite.dart';

import '../../../models/user_model.dart';

class ProfileDao {
  Future<UserProfileModel?> getProfile(DatabaseExecutor db, String userId) async {
    final rows = await db.query(
      'profiles',
      where: 'id = ?',
      whereArgs: [userId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return UserProfileModel.fromSql(rows.first);
  }

  Future<void> upsertProfile(
    DatabaseExecutor db,
    UserProfileModel profile,
  ) async {
    await db.insert(
      'profiles',
      profile.toSql(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<UserSettingsModel?> getSettings(
    DatabaseExecutor db,
    String userId, {
    bool biometricEnabled = true,
    bool pinEnabled = true,
  }) async {
    final rows = await db.query(
      'user_settings',
      where: 'user_id = ?',
      whereArgs: [userId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return UserSettingsModel.fromSql(
      rows.first,
      biometricEnabled: biometricEnabled,
      pinEnabled: pinEnabled,
    );
  }

  Future<void> upsertSettings(
    DatabaseExecutor db,
    UserSettingsModel settings,
  ) async {
    await db.insert(
      'user_settings',
      settings.toSql(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }
}
