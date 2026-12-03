enum TransactionType { expense, income }

class TransactionModel {
  final String id;
  final String title;
  final double amount;
  final TransactionType type;
  final String category;
  final String walletId;
  final String date; // YYYY-MM-DD
  final String timeLabel;
  final String? notes;
  final bool isSeed;

  const TransactionModel({
    required this.id,
    required this.title,
    required this.amount,
    required this.type,
    required this.category,
    required this.walletId,
    required this.date,
    required this.timeLabel,
    this.notes,
    this.isSeed = false,
  });

  TransactionModel copyWith({
    String? id,
    String? title,
    double? amount,
    TransactionType? type,
    String? category,
    String? walletId,
    String? date,
    String? timeLabel,
    String? notes,
    bool? isSeed,
  }) {
    return TransactionModel(
      id: id ?? this.id,
      title: title ?? this.title,
      amount: amount ?? this.amount,
      type: type ?? this.type,
      category: category ?? this.category,
      walletId: walletId ?? this.walletId,
      date: date ?? this.date,
      timeLabel: timeLabel ?? this.timeLabel,
      notes: notes ?? this.notes,
      isSeed: isSeed ?? this.isSeed,
    );
  }
}
