import '../core/money/money.dart';
import 'sync_mutation_model.dart';

enum TransactionType { expense, income }

class TransactionModel {
  final String id;
  final String userId;
  final String title;
  final double amount;
  final int? _amountCentavos;
  final TransactionType type;
  final String category;
  final String categoryId;
  final String walletId;
  final String date; // YYYY-MM-DD
  final String timeLabel;
  final String occurredAt;
  final String? notes;
  final String? transferGroupId;
  final bool isSeed;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;
  final LocalSyncStatus syncStatus;
  final int version;

  const TransactionModel({
    required this.id,
    this.userId = '',
    required this.title,
    required this.amount,
    int? amountCentavos,
    required this.type,
    required this.category,
    this.categoryId = '',
    required this.walletId,
    required this.date,
    required this.timeLabel,
    this.occurredAt = '',
    this.notes,
    this.transferGroupId,
    this.isSeed = false,
    this.createdAt = '',
    this.updatedAt = '',
    this.deletedAt,
    this.syncStatus = LocalSyncStatus.synced,
    this.version = 1,
  }) : _amountCentavos = amountCentavos;

  int get amountCentavos => _amountCentavos ?? Money.fromDouble(amount);

  TransactionModel copyWith({
    String? id,
    String? userId,
    String? title,
    double? amount,
    int? amountCentavos,
    TransactionType? type,
    String? category,
    String? categoryId,
    String? walletId,
    String? date,
    String? timeLabel,
    String? occurredAt,
    String? notes,
    String? transferGroupId,
    bool? isSeed,
    String? createdAt,
    String? updatedAt,
    String? deletedAt,
    LocalSyncStatus? syncStatus,
    int? version,
  }) {
    final nextCentavos = amountCentavos ??
        (amount != null ? Money.fromDouble(amount) : _amountCentavos);
    return TransactionModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      title: title ?? this.title,
      amount: amount ??
          (amountCentavos != null
              ? Money.toMajorDouble(amountCentavos)
              : this.amount),
      amountCentavos: nextCentavos,
      type: type ?? this.type,
      category: category ?? this.category,
      categoryId: categoryId ?? this.categoryId,
      walletId: walletId ?? this.walletId,
      date: date ?? this.date,
      timeLabel: timeLabel ?? this.timeLabel,
      occurredAt: occurredAt ?? this.occurredAt,
      notes: notes ?? this.notes,
      transferGroupId: transferGroupId ?? this.transferGroupId,
      isSeed: isSeed ?? this.isSeed,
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
        'wallet_id': walletId,
        'category_id': categoryId,
        'title': title,
        'amount_centavos': amountCentavos,
        'type': type.name,
        'tx_date': date,
        'time_label': timeLabel,
        'occurred_at': occurredAt.isEmpty ? '${date}T12:00:00Z' : occurredAt,
        'notes': notes,
        'transfer_group_id': transferGroupId,
        'is_seed': isSeed ? 1 : 0,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'deleted_at': deletedAt,
        'sync_status': syncStatus.name,
        'version': version,
      };

  Map<String, dynamic> toRemoteRpcPayload() => {
        'id': id,
        'wallet_id': walletId,
        'category_id': categoryId,
        'title': title,
        'amount_centavos': amountCentavos,
        'type': type.name,
        'tx_date': date,
        'time_label': timeLabel,
        'occurred_at': occurredAt.isEmpty ? '${date}T12:00:00Z' : occurredAt,
        'notes': notes,
      };

  factory TransactionModel.fromSql(
    Map<String, Object?> row, {
    String? resolvedCategoryName,
  }) {
    final centavos = (row['amount_centavos'] as int?) ?? 0;
    return TransactionModel(
      id: row['id'] as String,
      userId: (row['user_id'] as String?) ?? '',
      title: row['title'] as String,
      amount: Money.toMajorDouble(centavos),
      amountCentavos: centavos,
      type: TransactionType.values.byName((row['type'] as String?) ?? 'expense'),
      category: resolvedCategoryName ??
          (row['category_name'] as String?) ??
          'Others',
      categoryId: (row['category_id'] as String?) ?? '',
      walletId: row['wallet_id'] as String,
      date: row['tx_date'] as String,
      timeLabel: row['time_label'] as String,
      occurredAt: (row['occurred_at'] as String?) ?? '',
      notes: row['notes'] as String?,
      transferGroupId: row['transfer_group_id'] as String?,
      isSeed: ((row['is_seed'] as int?) ?? 0) == 1,
      createdAt: (row['created_at'] as String?) ?? '',
      updatedAt: (row['updated_at'] as String?) ?? '',
      deletedAt: row['deleted_at'] as String?,
      syncStatus: LocalSyncStatus.values.byName(
        (row['sync_status'] as String?) ?? 'synced',
      ),
      version: (row['version'] as int?) ?? 1,
    );
  }

  factory TransactionModel.fromJson(
    Map<String, dynamic> json, {
    String? resolvedCategoryName,
  }) {
    final centavos = (json['amount_centavos'] as num?)?.toInt() ?? 0;
    return TransactionModel(
      id: json['id'] as String,
      userId: (json['user_id'] as String?) ?? '',
      title: json['title'] as String,
      amount: Money.toMajorDouble(centavos),
      amountCentavos: centavos,
      type:
          TransactionType.values.byName((json['type'] as String?) ?? 'expense'),
      category: resolvedCategoryName ?? 'Others',
      categoryId: (json['category_id'] as String?) ?? '',
      walletId: json['wallet_id'] as String,
      date: (json['tx_date'] as String).substring(0, 10),
      timeLabel: json['time_label'] as String,
      occurredAt: (json['occurred_at'] as String?) ?? '',
      notes: json['notes'] as String?,
      transferGroupId: json['transfer_group_id'] as String?,
      isSeed: (json['is_seed'] as bool?) ?? false,
      createdAt: (json['created_at'] as String?) ?? '',
      updatedAt: (json['updated_at'] as String?) ?? '',
      deletedAt: json['deleted_at'] as String?,
      syncStatus: LocalSyncStatus.synced,
      version: (json['version'] as num?)?.toInt() ?? 1,
    );
  }
}
