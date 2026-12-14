import 'sync_mutation_model.dart';

class CategoryModel {
  final String id;
  final String userId;
  final String name;
  final String kind; // 'expense' | 'income' | 'transfer'
  final String iconKey;
  final bool isSystem;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;
  final LocalSyncStatus syncStatus;
  final int version;

  const CategoryModel({
    required this.id,
    required this.userId,
    required this.name,
    this.kind = 'expense',
    this.iconKey = 'category',
    this.isSystem = false,
    this.createdAt = '',
    this.updatedAt = '',
    this.deletedAt,
    this.syncStatus = LocalSyncStatus.synced,
    this.version = 1,
  });

  CategoryModel copyWith({
    String? id,
    String? userId,
    String? name,
    String? kind,
    String? iconKey,
    bool? isSystem,
    String? createdAt,
    String? updatedAt,
    String? deletedAt,
    LocalSyncStatus? syncStatus,
    int? version,
  }) {
    return CategoryModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      name: name ?? this.name,
      kind: kind ?? this.kind,
      iconKey: iconKey ?? this.iconKey,
      isSystem: isSystem ?? this.isSystem,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      syncStatus: syncStatus ?? this.syncStatus,
      version: version ?? this.version,
    );
  }

  Map<String, Object?> toSql() => {
        'id': id,
        'user_id': userId,
        'name': name,
        'kind': kind,
        'icon_key': iconKey,
        'is_system': isSystem ? 1 : 0,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'deleted_at': deletedAt,
        'sync_status': syncStatus.name,
        'version': version,
      };

  Map<String, dynamic> toRemotePayload() => {
        'id': id,
        'user_id': userId,
        'name': name,
        'kind': kind,
        'icon_key': iconKey,
        'is_system': isSystem,
        'deleted_at': deletedAt,
      };

  factory CategoryModel.fromSql(Map<String, Object?> row) {
    return CategoryModel(
      id: row['id'] as String,
      userId: row['user_id'] as String,
      name: row['name'] as String,
      kind: (row['kind'] as String?) ?? 'expense',
      iconKey: (row['icon_key'] as String?) ?? 'category',
      isSystem: ((row['is_system'] as int?) ?? 0) == 1,
      createdAt: (row['created_at'] as String?) ?? '',
      updatedAt: (row['updated_at'] as String?) ?? '',
      deletedAt: row['deleted_at'] as String?,
      syncStatus: LocalSyncStatus.values.byName(
        (row['sync_status'] as String?) ?? 'synced',
      ),
      version: (row['version'] as int?) ?? 1,
    );
  }

  factory CategoryModel.fromJson(Map<String, dynamic> json) {
    return CategoryModel(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      name: json['name'] as String,
      kind: (json['kind'] as String?) ?? 'expense',
      iconKey: (json['icon_key'] as String?) ?? 'category',
      isSystem: (json['is_system'] as bool?) ?? false,
      createdAt: (json['created_at'] as String?) ?? '',
      updatedAt: (json['updated_at'] as String?) ?? '',
      deletedAt: json['deleted_at'] as String?,
      syncStatus: LocalSyncStatus.synced,
      version: (json['version'] as int?) ?? 1,
    );
  }
}
