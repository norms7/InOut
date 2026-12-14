import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/budget_category_model.dart';
import '../../models/category_model.dart';
import 'supabase_client_provider.dart';

class BudgetRemoteApi {
  SupabaseClient get _client => SupabaseClientProvider.client;

  Future<List<CategoryModel>> fetchCategoriesDelta({String? sinceIsoUtc}) async {
    var query = _client.from('categories').select();
    if (sinceIsoUtc != null && sinceIsoUtc.isNotEmpty) {
      query = query.gt('updated_at', sinceIsoUtc);
    }
    final rows = await query.order('created_at', ascending: true);
    return rows.map(CategoryModel.fromJson).toList();
  }

  Future<List<BudgetCategoryModel>> fetchBudgetsDelta({
    String? sinceIsoUtc,
    Map<String, String> categoryNameById = const {},
  }) async {
    var query = _client.from('budgets').select();
    if (sinceIsoUtc != null && sinceIsoUtc.isNotEmpty) {
      query = query.gt('updated_at', sinceIsoUtc);
    }
    final rows = await query.order('created_at', ascending: true);
    return rows
        .map(
          (row) => BudgetCategoryModel.fromJson(
            row,
            categoryName:
                categoryNameById[row['category_id'] as String? ?? ''] ?? 'Others',
          ),
        )
        .toList();
  }

  Future<CategoryModel> upsertCategory(CategoryModel category) async {
    final row = await _client
        .from('categories')
        .upsert(category.toRemotePayload())
        .select()
        .single();
    return CategoryModel.fromJson(row);
  }

  Future<BudgetCategoryModel> upsertBudget(
    BudgetCategoryModel budget,
  ) async {
    final row = await _client
        .from('budgets')
        .upsert(budget.toRemotePayload(), onConflict: 'user_id,category_id,period_month')
        .select()
        .single();
    return BudgetCategoryModel.fromJson(row, categoryName: budget.category);
  }
}
