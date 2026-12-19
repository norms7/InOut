import 'sync_mutation_model.dart';

enum WalletTheme {
  gcash,
  maya,
  bdo,
  bpi,
  cash,
  unionbank,
  seabank,
  gotyme,
  custom,
}

class WalletModel {
  final String id;
  final String userId;
  final String name;
  final String shortName;
  final String accountMask;
  final String typeLabel;
  final String compactTypeLabel;
  final int balanceCentavos;
  final int totalReceivedCentavos;
  final int totalSpentCentavos;
  final WalletTheme theme;
  final int sortOrder;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;
  final LocalSyncStatus syncStatus;
  final int version;

  const WalletModel({
    required this.id,
    this.userId = '',
    required this.name,
    required this.shortName,
    required this.accountMask,
    required this.typeLabel,
    required this.compactTypeLabel,
    required this.balanceCentavos,
    required this.totalReceivedCentavos,
    required this.totalSpentCentavos,
    required this.theme,
    this.sortOrder = 100,
    this.createdAt = '',
    this.updatedAt = '',
    this.deletedAt,
    this.syncStatus = LocalSyncStatus.synced,
    this.version = 1,
  });

  WalletModel copyWith({
    String? id,
    String? userId,
    String? name,
    String? shortName,
    String? accountMask,
    String? typeLabel,
    String? compactTypeLabel,
    int? balanceCentavos,
    int? totalReceivedCentavos,
    int? totalSpentCentavos,
    WalletTheme? theme,
    int? sortOrder,
    String? createdAt,
    String? updatedAt,
    String? deletedAt,
    LocalSyncStatus? syncStatus,
    int? version,
  }) {
    return WalletModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      name: name ?? this.name,
      shortName: shortName ?? this.shortName,
      accountMask: accountMask ?? this.accountMask,
      typeLabel: typeLabel ?? this.typeLabel,
      compactTypeLabel: compactTypeLabel ?? this.compactTypeLabel,
      balanceCentavos: balanceCentavos ?? this.balanceCentavos,
      totalReceivedCentavos:
          totalReceivedCentavos ?? this.totalReceivedCentavos,
      totalSpentCentavos: totalSpentCentavos ?? this.totalSpentCentavos,
      theme: theme ?? this.theme,
      sortOrder: sortOrder ?? this.sortOrder,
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
        'short_name': shortName,
        'account_mask': accountMask,
        'type_label': typeLabel,
        'compact_type_label': compactTypeLabel,
        'theme': theme.name,
        'balance_centavos': balanceCentavos,
        'total_received_centavos': totalReceivedCentavos,
        'total_spent_centavos': totalSpentCentavos,
        'sort_order': theme == WalletTheme.cash ? 0 : sortOrder,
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
        'short_name': shortName,
        'account_mask': accountMask,
        'type_label': typeLabel,
        'compact_type_label': compactTypeLabel,
        'theme': theme.name,
        'balance_centavos': balanceCentavos,
        'total_received_centavos': totalReceivedCentavos,
        'total_spent_centavos': totalSpentCentavos,
        'sort_order': theme == WalletTheme.cash ? 0 : sortOrder,
        'deleted_at': deletedAt,
      };

  factory WalletModel.fromSql(Map<String, Object?> row) {
    return WalletModel(
      id: row['id'] as String,
      userId: row['user_id'] as String,
      name: row['name'] as String,
      shortName: row['short_name'] as String,
      accountMask: row['account_mask'] as String,
      typeLabel: row['type_label'] as String,
      compactTypeLabel: row['compact_type_label'] as String,
      balanceCentavos: (row['balance_centavos'] as int?) ?? 0,
      totalReceivedCentavos: (row['total_received_centavos'] as int?) ?? 0,
      totalSpentCentavos: (row['total_spent_centavos'] as int?) ?? 0,
      theme: WalletTheme.values.byName((row['theme'] as String?) ?? 'custom'),
      sortOrder: (row['sort_order'] as int?) ?? 100,
      createdAt: (row['created_at'] as String?) ?? '',
      updatedAt: (row['updated_at'] as String?) ?? '',
      deletedAt: row['deleted_at'] as String?,
      syncStatus: LocalSyncStatus.values.byName(
        (row['sync_status'] as String?) ?? 'synced',
      ),
      version: (row['version'] as int?) ?? 1,
    );
  }

  factory WalletModel.fromJson(Map<String, dynamic> json) {
    return WalletModel(
      id: json['id'] as String,
      userId: (json['user_id'] as String?) ?? '',
      name: json['name'] as String,
      shortName: json['short_name'] as String,
      accountMask: json['account_mask'] as String,
      typeLabel: json['type_label'] as String,
      compactTypeLabel: json['compact_type_label'] as String,
      balanceCentavos: (json['balance_centavos'] as num?)?.toInt() ?? 0,
      totalReceivedCentavos:
          (json['total_received_centavos'] as num?)?.toInt() ?? 0,
      totalSpentCentavos:
          (json['total_spent_centavos'] as num?)?.toInt() ?? 0,
      theme: WalletTheme.values.byName((json['theme'] as String?) ?? 'custom'),
      sortOrder: (json['sort_order'] as num?)?.toInt() ?? 100,
      createdAt: (json['created_at'] as String?) ?? '',
      updatedAt: (json['updated_at'] as String?) ?? '',
      deletedAt: json['deleted_at'] as String?,
      syncStatus: LocalSyncStatus.synced,
      version: (json['version'] as num?)?.toInt() ?? 1,
    );
  }
}
