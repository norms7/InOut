import 'package:flutter_test/flutter_test.dart';
import 'package:inout_finance/data_sources/local/daos/wallet_dao.dart';
import 'package:inout_finance/models/wallet_model.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';

class _PendingTransactionExecutor implements DatabaseExecutor {
  int walletInsertCount = 0;

  @override
  Future<List<Map<String, Object?>>> query(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
  }) async {
    return [];
  }

  @override
  Future<List<Map<String, Object?>>> rawQuery(
    String sql, [
    List<Object?>? arguments,
  ]) async {
    return [
      {'1': 1},
    ];
  }

  @override
  Future<int> insert(
    String table,
    Map<String, Object?> values, {
    String? nullColumnHack,
    ConflictAlgorithm? conflictAlgorithm,
  }) async {
    walletInsertCount++;
    return 1;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('does not replace a wallet balance while local transactions are pending',
      () async {
    final db = _PendingTransactionExecutor();
    const remoteWallet = WalletModel(
      id: 'wallet-id',
      name: 'Cash',
      shortName: 'Cash',
      accountMask: 'Physical PHP',
      typeLabel: 'Cash',
      compactTypeLabel: 'Cash',
      balanceCentavos: 10000,
      totalReceivedCentavos: 0,
      totalSpentCentavos: 0,
      theme: WalletTheme.cash,
    );

    await WalletDao().upsertFromCloudIfClean(db, remoteWallet);

    expect(db.walletInsertCount, 0);
  });
}
