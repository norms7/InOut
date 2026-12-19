import 'package:sqflite_sqlcipher/sqflite.dart';

import '../../../models/wallet_model.dart';

class WalletDao {
  Future<List<WalletModel>> getActiveWallets(
    DatabaseExecutor db,
    String userId,
  ) async {
    final rows = await db.query(
      'wallets',
      where: 'user_id = ? AND deleted_at IS NULL',
      whereArgs: [userId],
      orderBy: 'sort_order ASC, created_at ASC',
    );
    return rows.map(WalletModel.fromSql).toList();
  }

  Future<WalletModel?> getWalletById(
    DatabaseExecutor db,
    String walletId,
  ) async {
    final rows = await db.query(
      'wallets',
      where: 'id = ?',
      whereArgs: [walletId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return WalletModel.fromSql(rows.first);
  }

  Future<void> upsertWallet(DatabaseExecutor db, WalletModel wallet) async {
    await db.insert(
      'wallets',
      wallet.toSql(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> upsertFromCloudIfClean(
    DatabaseExecutor db,
    WalletModel remote,
  ) async {
    final existing = await getWalletById(db, remote.id);
    if (existing != null && existing.syncStatus.name == 'pending') {
      return;
    }
    final pendingTransactions = await db.rawQuery(
      "SELECT 1 FROM transactions WHERE wallet_id = ? "
      "AND sync_status = 'pending' LIMIT 1",
      [remote.id],
    );
    if (pendingTransactions.isNotEmpty) {
      return;
    }
    await upsertWallet(db, remote);
  }

  Future<void> updateBalances(
    DatabaseExecutor db, {
    required String walletId,
    required int balanceCentavos,
    required int totalReceivedCentavos,
    required int totalSpentCentavos,
    required String updatedAt,
  }) async {
    await db.update(
      'wallets',
      {
        'balance_centavos': balanceCentavos,
        'total_received_centavos':
            totalReceivedCentavos < 0 ? 0 : totalReceivedCentavos,
        'total_spent_centavos': totalSpentCentavos < 0 ? 0 : totalSpentCentavos,
        'updated_at': updatedAt,
      },
      where: 'id = ?',
      whereArgs: [walletId],
    );
  }

  Future<void> softDeleteWalletAndTransactions(
    DatabaseExecutor db, {
    required String walletId,
    required String userId,
    required String deletedAt,
  }) async {
    await db.update(
      'wallets',
      {
        'deleted_at': deletedAt,
        'updated_at': deletedAt,
        'sync_status': 'pending',
      },
      where: 'id = ? AND user_id = ?',
      whereArgs: [walletId, userId],
    );
    await db.update(
      'transactions',
      {
        'deleted_at': deletedAt,
        'updated_at': deletedAt,
        'sync_status': 'pending',
      },
      where: 'wallet_id = ? AND user_id = ? AND deleted_at IS NULL',
      whereArgs: [walletId, userId],
    );
  }
}
