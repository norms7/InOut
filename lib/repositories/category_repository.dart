import 'dart:convert';

import 'package:sqflite_sqlcipher/sqflite.dart';

import '../core/utils/uuid_generator.dart';
import '../data_sources/local/daos/category_dao.dart';
import '../data_sources/local/daos/sync_queue_dao.dart';
import '../data_sources/local/local_database_manager.dart';
import '../models/category_model.dart';
import '../models/sync_mutation_model.dart';

class CategoryRepository {
  final LocalDatabaseManager _dbManager;
  final CategoryDao _categoryDao;
  final SyncQueueDao _syncQueueDao;

  CategoryRepository({
    required LocalDatabaseManager dbManager,
    required CategoryDao categoryDao,
    required SyncQueueDao syncQueueDao,
  })  : _dbManager = dbManager,
        _categoryDao = categoryDao,
        _syncQueueDao = syncQueueDao;

  Future<List<CategoryModel>> loadActiveCategories(
    String userId, {
    String? kind,
  }) {
    return _categoryDao.getActiveCategories(
      _dbManager.database,
      userId,
      kind: kind,
    );
  }

  Future<CategoryModel> ensureCategory(
    DatabaseExecutor txn, {
    required String userId,
    required String name,
    String kind = 'expense',
    String iconKey = 'category',
    bool isSystem = false,
  }) async {
    final existing = await _categoryDao.findByName(txn, userId, name);
    if (existing != null) return existing;

    final nowIso = DateTime.now().toUtc().toIso8601String();
    final created = CategoryModel(
      id: UuidGenerator.v4(),
      userId: userId,
      name: name.trim(),
      kind: kind,
      iconKey: iconKey,
      isSystem: isSystem,
      createdAt: nowIso,
      updatedAt: nowIso,
      syncStatus: LocalSyncStatus.pending,
    );
    await _categoryDao.upsertCategory(txn, created);
    await _syncQueueDao.enqueue(
      txn,
      SyncMutationModel(
        id: UuidGenerator.v4(),
        entityType: SyncEntityType.category,
        entityId: created.id,
        operation: SyncOperation.upsert,
        payloadJson: jsonEncode(created.toRemotePayload()),
        baseVersion: created.version,
        createdAt: nowIso,
      ),
    );
    return created;
  }

  Future<CategoryModel> createCategory({
    required String userId,
    required String name,
    String kind = 'expense',
    String iconKey = 'category',
  }) async {
    final db = _dbManager.database;
    late CategoryModel result;
    await db.transaction((txn) async {
      result = await ensureCategory(
        txn,
        userId: userId,
        name: name,
        kind: kind,
        iconKey: iconKey,
      );
    });
    return result;
  }

  Future<void> softDeleteCategory({
    required String userId,
    required String categoryId,
  }) async {
    final db = _dbManager.database;
    final nowIso = DateTime.now().toUtc().toIso8601String();

    await db.transaction((txn) async {
      final cats = await _categoryDao.getActiveCategories(txn, userId);
      final target = cats.cast<CategoryModel?>().firstWhere(
            (c) => c?.id == categoryId,
            orElse: () => null,
          );
      if (target == null || target.isSystem) return;

      await _categoryDao.softDeleteCategory(
        txn,
        categoryId: categoryId,
        userId: userId,
        deletedAt: nowIso,
      );
      final deletedPayload = target.copyWith(
        deletedAt: nowIso,
        updatedAt: nowIso,
        syncStatus: LocalSyncStatus.pending,
      );
      await _syncQueueDao.enqueue(
        txn,
        SyncMutationModel(
          id: UuidGenerator.v4(),
          entityType: SyncEntityType.category,
          entityId: categoryId,
          operation: SyncOperation.upsert,
          payloadJson: jsonEncode(deletedPayload.toRemotePayload()),
          baseVersion: target.version,
          createdAt: nowIso,
        ),
      );
    });
  }
}
