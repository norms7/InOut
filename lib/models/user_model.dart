import 'sync_mutation_model.dart';

class UserProfileModel {
  final String id;
  final String name;
  final String email;
  final String initials;
  final String createdAt;
  final String updatedAt;
  final LocalSyncStatus syncStatus;
  final int version;

  const UserProfileModel({
    this.id = '',
    required this.name,
    required this.email,
    required this.initials,
    this.createdAt = '',
    this.updatedAt = '',
    this.syncStatus = LocalSyncStatus.synced,
    this.version = 1,
  });

  UserProfileModel copyWith({
    String? id,
    String? name,
    String? email,
    String? initials,
    String? createdAt,
    String? updatedAt,
    LocalSyncStatus? syncStatus,
    int? version,
  }) {
    return UserProfileModel(
      id: id ?? this.id,
      name: name ?? this.name,
      email: email ?? this.email,
      initials: initials ?? this.initials,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      syncStatus: syncStatus ?? this.syncStatus,
      version: version ?? this.version,
    );
  }

  Map<String, Object?> toSql() => {
        'id': id,
        'full_name': name,
        'email': email,
        'initials': initials,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'sync_status': syncStatus.name,
        'version': version,
      };

  Map<String, dynamic> toRemotePayload() => {
        'id': id,
        'full_name': name,
        'email': email,
        'initials': initials,
      };

  factory UserProfileModel.fromSql(Map<String, Object?> row) {
    return UserProfileModel(
      id: row['id'] as String,
      name: row['full_name'] as String,
      email: row['email'] as String,
      initials: row['initials'] as String,
      createdAt: (row['created_at'] as String?) ?? '',
      updatedAt: (row['updated_at'] as String?) ?? '',
      syncStatus: LocalSyncStatus.values.byName(
        (row['sync_status'] as String?) ?? 'synced',
      ),
      version: (row['version'] as int?) ?? 1,
    );
  }

  factory UserProfileModel.fromJson(Map<String, dynamic> json) {
    return UserProfileModel(
      id: json['id'] as String,
      name: (json['full_name'] as String?) ?? '',
      email: (json['email'] as String?) ?? '',
      initials: (json['initials'] as String?) ?? 'IO',
      createdAt: (json['created_at'] as String?) ?? '',
      updatedAt: (json['updated_at'] as String?) ?? '',
      syncStatus: LocalSyncStatus.synced,
      version: (json['version'] as int?) ?? 1,
    );
  }
}

class UserSettingsModel {
  final String userId;
  final String currency;
  final bool notificationsEnabled;
  final bool biometricEnabled;
  final bool pinEnabled;
  final bool darkMode;
  final bool hideBalance;
  final String updatedAt;
  final LocalSyncStatus syncStatus;
  final int version;

  const UserSettingsModel({
    this.userId = '',
    required this.currency,
    required this.notificationsEnabled,
    required this.biometricEnabled,
    required this.pinEnabled,
    required this.darkMode,
    this.hideBalance = false,
    this.updatedAt = '',
    this.syncStatus = LocalSyncStatus.synced,
    this.version = 1,
  });

  UserSettingsModel copyWith({
    String? userId,
    String? currency,
    bool? notificationsEnabled,
    bool? biometricEnabled,
    bool? pinEnabled,
    bool? darkMode,
    bool? hideBalance,
    String? updatedAt,
    LocalSyncStatus? syncStatus,
    int? version,
  }) {
    return UserSettingsModel(
      userId: userId ?? this.userId,
      currency: currency ?? this.currency,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      biometricEnabled: biometricEnabled ?? this.biometricEnabled,
      pinEnabled: pinEnabled ?? this.pinEnabled,
      darkMode: darkMode ?? this.darkMode,
      hideBalance: hideBalance ?? this.hideBalance,
      updatedAt: updatedAt ?? this.updatedAt,
      syncStatus: syncStatus ?? this.syncStatus,
      version: version ?? this.version,
    );
  }

  Map<String, Object?> toSql() => {
        'user_id': userId,
        'currency': currency,
        'notifications_enabled': notificationsEnabled ? 1 : 0,
        'dark_mode': darkMode ? 1 : 0,
        'hide_balance': hideBalance ? 1 : 0,
        'updated_at': updatedAt,
        'sync_status': syncStatus.name,
        'version': version,
      };

  Map<String, dynamic> toRemotePayload() => {
        'user_id': userId,
        'currency': currency,
        'notifications_enabled': notificationsEnabled,
        'dark_mode': darkMode,
        'hide_balance': hideBalance,
      };

  factory UserSettingsModel.fromSql(
    Map<String, Object?> row, {
    bool biometricEnabled = true,
    bool pinEnabled = true,
  }) {
    return UserSettingsModel(
      userId: row['user_id'] as String,
      currency: (row['currency'] as String?) ?? 'PHP (₱)',
      notificationsEnabled: ((row['notifications_enabled'] as int?) ?? 1) == 1,
      biometricEnabled: biometricEnabled,
      pinEnabled: pinEnabled,
      darkMode: ((row['dark_mode'] as int?) ?? 0) == 1,
      hideBalance: ((row['hide_balance'] as int?) ?? 0) == 1,
      updatedAt: (row['updated_at'] as String?) ?? '',
      syncStatus: LocalSyncStatus.values.byName(
        (row['sync_status'] as String?) ?? 'synced',
      ),
      version: (row['version'] as int?) ?? 1,
    );
  }

  factory UserSettingsModel.fromJson(
    Map<String, dynamic> json, {
    bool biometricEnabled = true,
    bool pinEnabled = true,
  }) {
    return UserSettingsModel(
      userId: (json['user_id'] as String?) ?? '',
      currency: (json['currency'] as String?) ?? 'PHP (₱)',
      notificationsEnabled: (json['notifications_enabled'] as bool?) ?? true,
      biometricEnabled: biometricEnabled,
      pinEnabled: pinEnabled,
      darkMode: (json['dark_mode'] as bool?) ?? false,
      hideBalance: (json['hide_balance'] as bool?) ?? false,
      updatedAt: (json['updated_at'] as String?) ?? '',
      syncStatus: LocalSyncStatus.synced,
      version: (json['version'] as int?) ?? 1,
    );
  }
}
