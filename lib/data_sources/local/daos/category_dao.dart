import 'package:sqflite_sqlcipher/sqflite.dart';

import '../../../models/category_model.dart';

class CategoryDao {
  Future<List<CategoryModel>> getActiveCategories(
    DatabaseExecutor db,
    String userId, {
    String? kind,
  }) async {
    final where = kind == null
        ? 'user_id = ? AND deleted_at IS NULL'
        : 'user_id = ? AND deleted_at IS NULL AND kind = ?';
    final args = kind == null ? [userId] : [userId, kind];
    final rows = await db.query(
      'categories',
      where: where,
      whereArgs: args,
      orderBy: 'is_system ASC, created_at ASC',
    );
    return rows.map(CategoryModel.fromSql).toList();
  }

  Future<CategoryModel?> findByName(
    DatabaseExecutor db,
    String userId,
    String name,
  ) async {
    final rows = await db.query(
      'categories',
      where: 'user_id = ? AND lower(name) = lower(?) AND deleted_at IS NULL',
      whereArgs: [userId, name.trim()],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return CategoryModel.fromSql(rows.first);
  }

  Future<void> upsertCategory(
    DatabaseExecutor db,
    CategoryModel category,
  ) async {
    await db.insert(
      'categories',
      category.toSql(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<bool> upsertFromCloudIfClean(
    DatabaseExecutor db,
    CategoryModel remote,
  ) async {
    final existing = await db.query(
      'categories',
      columns: ['sync_status'],
      where: 'id = ?',
      whereArgs: [remote.id],
      limit: 1,
    );
    if (existing.isNotEmpty && existing.first['sync_status'] == 'pending') {
      return false;
    }
    await upsertCategory(db, remote);
    return true;
  }

  Future<void> softDeleteCategory(
    DatabaseExecutor db, {
    required String categoryId,
    required String userId,
    required String deletedAt,
  }) async {
    await db.update(
      'categories',
      {
        'deleted_at': deletedAt,
        'updated_at': deletedAt,
        'sync_status': 'pending',
      },
      where: 'id = ? AND user_id = ? AND is_system = 0',
      whereArgs: [categoryId, userId],
    );
  }
}
