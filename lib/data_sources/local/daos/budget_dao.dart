import 'package:sqflite_sqlcipher/sqflite.dart';

import '../../../models/budget_category_model.dart';

class BudgetDao {
  Future<List<BudgetCategoryModel>> getMonthlyBudgets(
    DatabaseExecutor db,
    String userId,
    String periodMonth,
  ) async {
    final rows = await db.rawQuery(
      '''
      SELECT b.*, c.name AS category_name,
        COALESCE((
          SELECT SUM(t.amount_centavos)
          FROM transactions t
          WHERE t.user_id = b.user_id
            AND t.category_id = b.category_id
            AND t.type = 'expense'
            AND t.deleted_at IS NULL
            AND substr(t.tx_date, 1, 7) = b.period_month
        ), 0) AS spent_centavos
      FROM budgets b
      INNER JOIN categories c ON c.id = b.category_id
      WHERE b.user_id = ?
        AND b.period_month = ?
        AND b.deleted_at IS NULL
        AND c.deleted_at IS NULL
      ORDER BY b.created_at ASC
      ''',
      [userId, periodMonth],
    );

    return rows
        .map(
          (row) => BudgetCategoryModel.fromSql(
            row,
            categoryName: (row['category_name'] as String?) ?? 'Others',
            spentCentavos: (row['spent_centavos'] as int?) ?? 0,
          ),
        )
        .toList();
  }

  Future<void> upsertBudget(
    DatabaseExecutor db,
    BudgetCategoryModel budget,
  ) async {
    await db.insert(
      'budgets',
      budget.toSql(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> softDeleteBudget(
    DatabaseExecutor db, {
    required String budgetId,
    required String userId,
    required String deletedAt,
  }) async {
    await db.update(
      'budgets',
      {
        'deleted_at': deletedAt,
        'updated_at': deletedAt,
        'sync_status': 'pending',
      },
      where: 'id = ? AND user_id = ?',
      whereArgs: [budgetId, userId],
    );
  }
}
