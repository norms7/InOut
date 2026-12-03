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
  final String name;
  final String shortName;
  final String accountMask;
  final String typeLabel;
  final String compactTypeLabel;
  final double balance;
  final double totalReceived;
  final double totalSpent;
  final WalletTheme theme;

  const WalletModel({
    required this.id,
    required this.name,
    required this.shortName,
    required this.accountMask,
    required this.typeLabel,
    required this.compactTypeLabel,
    required this.balance,
    required this.totalReceived,
    required this.totalSpent,
    required this.theme,
  });

  WalletModel copyWith({
    String? id,
    String? name,
    String? shortName,
    String? accountMask,
    String? typeLabel,
    String? compactTypeLabel,
    double? balance,
    double? totalReceived,
    double? totalSpent,
    WalletTheme? theme,
  }) {
    return WalletModel(
      id: id ?? this.id,
      name: name ?? this.name,
      shortName: shortName ?? this.shortName,
      accountMask: accountMask ?? this.accountMask,
      typeLabel: typeLabel ?? this.typeLabel,
      compactTypeLabel: compactTypeLabel ?? this.compactTypeLabel,
      balance: balance ?? this.balance,
      totalReceived: totalReceived ?? this.totalReceived,
      totalSpent: totalSpent ?? this.totalSpent,
      theme: theme ?? this.theme,
    );
  }
}
