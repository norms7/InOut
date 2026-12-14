import 'dart:convert';

import '../core/utils/uuid_generator.dart';
import '../data_sources/local/daos/budget_dao.dart';
import '../data_sources/local/daos/category_dao.dart';
import '../data_sources/local/daos/sync_queue_dao.dart';
import '../data_sources/local/local_database_manager.dart';
import '../models/budget_category_model.dart';
import '../models/sync_mutation_model.dart';
import 'category_repository.dart';

class BudgetRepository {
  final LocalDatabaseManager _dbManager;
  final BudgetDao _budgetDao;
  final CategoryDao _categoryDao;
  final SyncQueueDao _syncQueueDao;
  final CategoryRepository _categoryRepository;

  BudgetRepository({
    required LocalDatabaseManager dbManager,
    required BudgetDao budgetDao,
    required CategoryDao categoryDao,
    required SyncQueueDao syncQueueDao,
    required CategoryRepository categoryRepository,
  })  : _dbManager = dbManager,
        _budgetDao = budgetDao,
        _categoryDao = categoryDao,
        _syncQueueDao = syncQueueDao,
        _categoryRepository = categoryRepository;

  Future<List<BudgetCategoryModel>> loadMonthlyBudgets(
    String userId,
    String periodMonth,
  ) {
    return _budgetDao.getMonthlyBudgets(
      _dbManager.database,
      userId,
      periodMonth,
    );
  }

  Future<BudgetCategoryModel> upsertBudgetLimit({
    required String userId,
    required String categoryName,
    required String periodMonth,
    required int limitCentavos,
  }) async {
    final db = _dbManager.database;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final safeLimit = limitCentavos < 50000 ? 50000 : limitCentavos;
    late BudgetCategoryModel saved;

    await db.transaction((txn) async {
      final cat = await _categoryRepository.ensureCategory(
        txn,
        userId: userId,
        name: categoryName,
        kind: 'expense',
      );
      final existing = await _budgetDao.getMonthlyBudgets(
        txn,
        userId,
        periodMonth,
      );
      final match = existing.cast<BudgetCategoryModel?>().firstWhere(
            (b) => b?.categoryId == cat.id,
            orElse: () => null,
          );

      saved = (match != null)
          ? match.copyWith(
              limitCentavos: safeLimit,
              updatedAt: nowIso,
              syncStatus: LocalSyncStatus.pending,
              version: match.version + 1,
            )
          : BudgetCategoryModel(
              id: UuidGenerator.v4(),
              userId: userId,
              categoryId: cat.id,
              category: cat.name,
              periodMonth: periodMonth,
              baselineSpent: 0,
              limit: safeLimit / 100.0,
              limitCentavos: safeLimit,
              createdAt: nowIso,
              updatedAt: nowIso,
              syncStatus: LocalSyncStatus.pending,
            );

      await _budgetDao.upsertBudget(txn, saved);
      await _syncQueueDao.enqueue(
        txn,
        SyncMutationModel(
          id: UuidGenerator.v4(),
          entityType: SyncEntityType.budget,
          entityId: saved.id,
          operation: SyncOperation.upsert,
          payloadJson: jsonEncode(saved.toRemotePayload()),
          baseVersion: match?.version ?? 1,
          createdAt: nowIso,
        ),
      );
    });

    return saved;
  }

  Future<void> deleteBudgetCategory({
    required String userId,
    required String categoryName,
    required String periodMonth,
  }) async {
    final db = _dbManager.database;
    final nowIso = DateTime.now().toUtc().toIso8601String();

    await db.transaction((txn) async {
      final budgets = await _budgetDao.getMonthlyBudgets(
        txn,
        userId,
        periodMonth,
      );
      if (budgets.length <= 1) return;

      final targetBudget = budgets.cast<BudgetCategoryModel?>().firstWhere(
            (b) => b?.category.toLowerCase() == categoryName.trim().toLowerCase(),
            orElse: () => null,
          );
      if (targetBudget == null) return;

      await _budgetDao.softDeleteBudget(
        txn,
        budgetId: targetBudget.id,
        userId: userId,
        deletedAt: nowIso,
      );
      final deletedBudget = targetBudget.copyWith(
        deletedAt: nowIso,
        updatedAt: nowIso,
        syncStatus: LocalSyncStatus.pending,
      );
      await _syncQueueDao.enqueue(
        txn,
        SyncMutationModel(
          id: UuidGenerator.v4(),
          entityType: SyncEntityType.budget,
          entityId: deletedBudget.id,
          operation: SyncOperation.upsert,
          payloadJson: jsonEncode(deletedBudget.toRemotePayload()),
          baseVersion: targetBudget.version,
          createdAt: nowIso,
        ),
      );

      final cat = await _categoryDao.findByName(txn, userId, categoryName);
      if (cat != null && !cat.isSystem) {
        await _categoryDao.softDeleteCategory(
          txn,
          categoryId: cat.id,
          userId: userId,
          deletedAt: nowIso,
        );
        final deletedCat = cat.copyWith(
          deletedAt: nowIso,
          updatedAt: nowIso,
          syncStatus: LocalSyncStatus.pending,
        );
        await _syncQueueDao.enqueue(
          txn,
          SyncMutationModel(
            id: UuidGenerator.v4(),
            entityType: SyncEntityType.category,
            entityId: cat.id,
            operation: SyncOperation.upsert,
            payloadJson: jsonEncode(deletedCat.toRemotePayload()),
            baseVersion: cat.version,
            createdAt: nowIso,
          ),
        );
      }
    });
  }
}
