import 'sync_mutation_model.dart';

class BudgetCategoryModel {
  final String id;
  final String userId;
  final String categoryId;
  final String category;
  final String periodMonth;
  final int baselineSpentCentavos;
  final int limitCentavos;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;
  final LocalSyncStatus syncStatus;
  final int version;

  const BudgetCategoryModel({
    this.id = '',
    this.userId = '',
    this.categoryId = '',
    required this.category,
    this.periodMonth = '2026-12',
    required this.baselineSpentCentavos,
    required this.limitCentavos,
    this.createdAt = '',
    this.updatedAt = '',
    this.deletedAt,
    this.syncStatus = LocalSyncStatus.synced,
    this.version = 1,
  });

  BudgetCategoryModel copyWith({
    String? id,
    String? userId,
    String? categoryId,
    String? category,
    String? periodMonth,
    int? baselineSpentCentavos,
    int? limitCentavos,
    String? createdAt,
    String? updatedAt,
    String? deletedAt,
    LocalSyncStatus? syncStatus,
    int? version,
  }) {
    return BudgetCategoryModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      categoryId: categoryId ?? this.categoryId,
      category: category ?? this.category,
      periodMonth: periodMonth ?? this.periodMonth,
      baselineSpentCentavos:
          baselineSpentCentavos ?? this.baselineSpentCentavos,
      limitCentavos: limitCentavos ?? this.limitCentavos,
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
        'category_id': categoryId,
        'period_month': periodMonth,
        'limit_centavos': limitCentavos,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'deleted_at': deletedAt,
        'sync_status': syncStatus.name,
        'version': version,
      };

  Map<String, dynamic> toRemotePayload() => {
        'id': id,
        'user_id': userId,
        'category_id': categoryId,
        'period_month': periodMonth,
        'limit_centavos': limitCentavos,
        'deleted_at': deletedAt,
      };

  factory BudgetCategoryModel.fromSql(
    Map<String, Object?> row, {
    required String categoryName,
    int spentCentavos = 0,
  }) {
    return BudgetCategoryModel(
      id: row['id'] as String,
      userId: row['user_id'] as String,
      categoryId: row['category_id'] as String,
      category: categoryName,
      periodMonth: row['period_month'] as String,
      baselineSpentCentavos: spentCentavos,
      limitCentavos: (row['limit_centavos'] as int?) ?? 300000,
      createdAt: (row['created_at'] as String?) ?? '',
      updatedAt: (row['updated_at'] as String?) ?? '',
      deletedAt: row['deleted_at'] as String?,
      syncStatus: LocalSyncStatus.values.byName(
        (row['sync_status'] as String?) ?? 'synced',
      ),
      version: (row['version'] as int?) ?? 1,
    );
  }

  factory BudgetCategoryModel.fromJson(
    Map<String, dynamic> json, {
    required String categoryName,
  }) {
    return BudgetCategoryModel(
      id: json['id'] as String,
      userId: (json['user_id'] as String?) ?? '',
      categoryId: json['category_id'] as String,
      category: categoryName,
      periodMonth: json['period_month'] as String,
      baselineSpentCentavos: 0,
      limitCentavos: (json['limit_centavos'] as num?)?.toInt() ?? 300000,
      createdAt: (json['created_at'] as String?) ?? '',
      updatedAt: (json['updated_at'] as String?) ?? '',
      deletedAt: json['deleted_at'] as String?,
      syncStatus: LocalSyncStatus.synced,
      version: (json['version'] as num?)?.toInt() ?? 1,
    );
  }
}
