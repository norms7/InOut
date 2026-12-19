import 'package:sqflite_sqlcipher/sqflite.dart';

import '../../../models/transaction_model.dart';

class TransactionDao {
  Future<List<TransactionModel>> getTransactions(
    DatabaseExecutor db,
    String userId, {
    String? searchQuery,
    String? walletId,
    String? categoryName,
    TransactionType? type,
    int? limit,
  }) async {
    final whereParts = <String>[
      't.user_id = ?',
      't.deleted_at IS NULL',
    ];
    final args = <Object?>[userId];

    if (walletId != null && walletId.isNotEmpty && walletId != 'all') {
      whereParts.add('t.wallet_id = ?');
      args.add(walletId);
    }
    if (categoryName != null &&
        categoryName.isNotEmpty &&
        categoryName != 'all') {
      whereParts.add('lower(c.name) = lower(?)');
      args.add(categoryName);
    }
    if (type != null) {
      whereParts.add('t.type = ?');
      args.add(type.name);
    }
    if (searchQuery != null && searchQuery.trim().isNotEmpty) {
      final likePattern = '%${searchQuery.trim().toLowerCase()}%';
      whereParts.add(
        '(lower(t.title) LIKE ? OR lower(COALESCE(t.notes, \'\')) LIKE ?)',
      );
      args.add(likePattern);
      args.add(likePattern);
    }

    final limitClause = limit != null ? 'LIMIT $limit' : '';
    final rows = await db.rawQuery(
      '''
      SELECT t.*, c.name AS category_name
      FROM transactions t
      INNER JOIN categories c ON c.id = t.category_id
      WHERE ${whereParts.join(' AND ')}
      ORDER BY t.tx_date DESC, t.occurred_at DESC
      $limitClause
      ''',
      args,
    );

    return rows
        .map(
          (row) => TransactionModel.fromSql(
            row,
            resolvedCategoryName: row['category_name'] as String?,
          ),
        )
        .toList();
  }

  Future<TransactionModel?> getById(DatabaseExecutor db, String id) async {
    final rows = await db.rawQuery(
      '''
      SELECT t.*, c.name AS category_name
      FROM transactions t
      INNER JOIN categories c ON c.id = t.category_id
      WHERE t.id = ?
      LIMIT 1
      ''',
      [id],
    );
    if (rows.isEmpty) return null;
    return TransactionModel.fromSql(
      rows.first,
      resolvedCategoryName: rows.first['category_name'] as String?,
    );
  }

  Future<List<TransactionModel>> getByTransferGroupId(
    DatabaseExecutor db, {
    required String userId,
    required String transferGroupId,
  }) async {
    final rows = await db.rawQuery(
      '''
      SELECT t.*, c.name AS category_name
      FROM transactions t
      INNER JOIN categories c ON c.id = t.category_id
      WHERE t.user_id = ? AND t.transfer_group_id = ?
      ORDER BY t.id
      ''',
      [userId, transferGroupId],
    );
    return rows
        .map(
          (row) => TransactionModel.fromSql(
            row,
            resolvedCategoryName: row['category_name'] as String?,
          ),
        )
        .toList();
  }

  Future<void> upsertTransaction(
    DatabaseExecutor db,
    TransactionModel tx,
  ) async {
    await db.insert(
      'transactions',
      tx.toSql(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<String?> getCategoryName(
    DatabaseExecutor db, {
    required String categoryId,
    required String userId,
  }) async {
    final rows = await db.query(
      'categories',
      columns: ['name'],
      where: 'id = ? AND user_id = ?',
      whereArgs: [categoryId, userId],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first['name'] as String?;
  }

  Future<void> softDeleteTransaction(
    DatabaseExecutor db, {
    required String id,
    required String deletedAt,
  }) async {
    await db.update(
      'transactions',
      {
        'deleted_at': deletedAt,
        'updated_at': deletedAt,
        'sync_status': 'pending',
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }
}
