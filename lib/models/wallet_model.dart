import '../core/money/money.dart';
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
  final double balance;
  final double totalReceived;
  final double totalSpent;
  final int? _balanceCentavos;
  final int? _totalReceivedCentavos;
  final int? _totalSpentCentavos;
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
    required this.balance,
    required this.totalReceived,
    required this.totalSpent,
    int? balanceCentavos,
    int? totalReceivedCentavos,
    int? totalSpentCentavos,
    required this.theme,
    this.sortOrder = 100,
    this.createdAt = '',
    this.updatedAt = '',
    this.deletedAt,
    this.syncStatus = LocalSyncStatus.synced,
    this.version = 1,
  })  : _balanceCentavos = balanceCentavos,
        _totalReceivedCentavos = totalReceivedCentavos,
        _totalSpentCentavos = totalSpentCentavos;

  int get balanceCentavos => _balanceCentavos ?? Money.fromDouble(balance);
  int get totalReceivedCentavos =>
      _totalReceivedCentavos ?? Money.fromDouble(totalReceived);
  int get totalSpentCentavos =>
      _totalSpentCentavos ?? Money.fromDouble(totalSpent);

  WalletModel copyWith({
    String? id,
    String? userId,
    String? name,
    String? shortName,
    String? accountMask,
    String? typeLabel,
    String? compactTypeLabel,
    double? balance,
    double? totalReceived,
    double? totalSpent,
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
    final nextBalCentavos = balanceCentavos ??
        (balance != null ? Money.fromDouble(balance) : _balanceCentavos);
    final nextRecCentavos = totalReceivedCentavos ??
        (totalReceived != null
            ? Money.fromDouble(totalReceived)
            : _totalReceivedCentavos);
    final nextSpentCentavos = totalSpentCentavos ??
        (totalSpent != null
            ? Money.fromDouble(totalSpent)
            : _totalSpentCentavos);

    return WalletModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      name: name ?? this.name,
      shortName: shortName ?? this.shortName,
      accountMask: accountMask ?? this.accountMask,
      typeLabel: typeLabel ?? this.typeLabel,
      compactTypeLabel: compactTypeLabel ?? this.compactTypeLabel,
      balance: balance ??
          (balanceCentavos != null
              ? Money.toMajorDouble(balanceCentavos)
              : this.balance),
      totalReceived: totalReceived ??
          (totalReceivedCentavos != null
              ? Money.toMajorDouble(totalReceivedCentavos)
              : this.totalReceived),
      totalSpent: totalSpent ??
          (totalSpentCentavos != null
              ? Money.toMajorDouble(totalSpentCentavos)
              : this.totalSpent),
      balanceCentavos: nextBalCentavos,
      totalReceivedCentavos: nextRecCentavos,
      totalSpentCentavos: nextSpentCentavos,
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
    final bal = (row['balance_centavos'] as int?) ?? 0;
    final rec = (row['total_received_centavos'] as int?) ?? 0;
    final spent = (row['total_spent_centavos'] as int?) ?? 0;
    return WalletModel(
      id: row['id'] as String,
      userId: row['user_id'] as String,
      name: row['name'] as String,
      shortName: row['short_name'] as String,
      accountMask: row['account_mask'] as String,
      typeLabel: row['type_label'] as String,
      compactTypeLabel: row['compact_type_label'] as String,
      balance: Money.toMajorDouble(bal),
      totalReceived: Money.toMajorDouble(rec),
      totalSpent: Money.toMajorDouble(spent),
      balanceCentavos: bal,
      totalReceivedCentavos: rec,
      totalSpentCentavos: spent,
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
    final bal = (json['balance_centavos'] as num?)?.toInt() ?? 0;
    final rec = (json['total_received_centavos'] as num?)?.toInt() ?? 0;
    final spent = (json['total_spent_centavos'] as num?)?.toInt() ?? 0;
    return WalletModel(
      id: json['id'] as String,
      userId: (json['user_id'] as String?) ?? '',
      name: json['name'] as String,
      shortName: json['short_name'] as String,
      accountMask: json['account_mask'] as String,
      typeLabel: json['type_label'] as String,
      compactTypeLabel: json['compact_type_label'] as String,
      balance: Money.toMajorDouble(bal),
      totalReceived: Money.toMajorDouble(rec),
      totalSpent: Money.toMajorDouble(spent),
      balanceCentavos: bal,
      totalReceivedCentavos: rec,
      totalSpentCentavos: spent,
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
