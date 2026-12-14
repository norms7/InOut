import '../core/money/money.dart';
import 'sync_mutation_model.dart';

class BudgetCategoryModel {
  final String id;
  final String userId;
  final String categoryId;
  final String category;
  final String periodMonth;
  final double baselineSpent;
  final double limit;
  final int? _limitCentavos;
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
    required this.baselineSpent,
    required this.limit,
    int? limitCentavos,
    this.createdAt = '',
    this.updatedAt = '',
    this.deletedAt,
    this.syncStatus = LocalSyncStatus.synced,
    this.version = 1,
  }) : _limitCentavos = limitCentavos;

  int get limitCentavos => _limitCentavos ?? Money.fromDouble(limit);

  BudgetCategoryModel copyWith({
    String? id,
    String? userId,
    String? categoryId,
    String? category,
    String? periodMonth,
    double? baselineSpent,
    double? limit,
    int? limitCentavos,
    String? createdAt,
    String? updatedAt,
    String? deletedAt,
    LocalSyncStatus? syncStatus,
    int? version,
  }) {
    final nextLimitCentavos = limitCentavos ??
        (limit != null ? Money.fromDouble(limit) : _limitCentavos);
    return BudgetCategoryModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      categoryId: categoryId ?? this.categoryId,
      category: category ?? this.category,
      periodMonth: periodMonth ?? this.periodMonth,
      baselineSpent: baselineSpent ?? this.baselineSpent,
      limit: limit ??
          (limitCentavos != null
              ? Money.toMajorDouble(limitCentavos)
              : this.limit),
      limitCentavos: nextLimitCentavos,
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
    final limitCent = (row['limit_centavos'] as int?) ?? 300000;
    return BudgetCategoryModel(
      id: row['id'] as String,
      userId: row['user_id'] as String,
      categoryId: row['category_id'] as String,
      category: categoryName,
      periodMonth: row['period_month'] as String,
      baselineSpent: Money.toMajorDouble(spentCentavos),
      limit: Money.toMajorDouble(limitCent),
      limitCentavos: limitCent,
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
    final limitCent = (json['limit_centavos'] as num?)?.toInt() ?? 300000;
    return BudgetCategoryModel(
      id: json['id'] as String,
      userId: (json['user_id'] as String?) ?? '',
      categoryId: json['category_id'] as String,
      category: categoryName,
      periodMonth: json['period_month'] as String,
      baselineSpent: 0,
      limit: Money.toMajorDouble(limitCent),
      limitCentavos: limitCent,
      createdAt: (json['created_at'] as String?) ?? '',
      updatedAt: (json['updated_at'] as String?) ?? '',
      deletedAt: json['deleted_at'] as String?,
      syncStatus: LocalSyncStatus.synced,
      version: (json['version'] as num?)?.toInt() ?? 1,
    );
  }
}
