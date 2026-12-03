class BudgetCategoryModel {
  final String category;
  final double baselineSpent;
  final double limit;

  const BudgetCategoryModel({
    required this.category,
    required this.baselineSpent,
    required this.limit,
  });

  BudgetCategoryModel copyWith({
    String? category,
    double? baselineSpent,
    double? limit,
  }) {
    return BudgetCategoryModel(
      category: category ?? this.category,
      baselineSpent: baselineSpent ?? this.baselineSpent,
      limit: limit ?? this.limit,
    );
  }
}
