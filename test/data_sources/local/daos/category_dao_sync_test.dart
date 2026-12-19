import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:inout_finance/data_sources/local/daos/category_dao.dart';
import 'package:inout_finance/models/category_model.dart';
import 'package:inout_finance/models/sync_mutation_model.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';

import '../../../support/sqlite_test_database.dart';

void main() {
  late Directory directory;
  late Database database;
  late CategoryDao dao;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('inout-category-sync-');
    database = await SqliteTestDatabase.open(
      '${directory.path}${Platform.pathSeparator}categories.db',
    );
    dao = CategoryDao();
    await SqliteTestDatabase.seedUser(database, 'user-a');
    await dao.upsertCategory(
      database,
      const CategoryModel(
        id: 'category-a',
        userId: 'user-a',
        name: 'Local name',
        syncStatus: LocalSyncStatus.pending,
        version: 1,
      ),
    );
  });

  tearDown(() async {
    if (database.isOpen) await database.close();
    await directory.delete(recursive: true);
  });

  test('preserves a pending local category from cloud pull overwrite',
      () async {
    final accepted = await dao.upsertFromCloudIfClean(
      database,
      const CategoryModel(
        id: 'category-a',
        userId: 'user-a',
        name: 'Remote name',
        version: 2,
      ),
    );

    final local = (await dao.getActiveCategories(database, 'user-a')).single;
    expect(accepted, isFalse);
    expect(local.name, 'Local name');
    expect(local.syncStatus, LocalSyncStatus.pending);
  });

  test('accepts a remote category after local changes are synchronized',
      () async {
    await dao.upsertCategory(
      database,
      const CategoryModel(
        id: 'category-a',
        userId: 'user-a',
        name: 'Local name',
        syncStatus: LocalSyncStatus.synced,
        version: 1,
      ),
    );

    final accepted = await dao.upsertFromCloudIfClean(
      database,
      const CategoryModel(
        id: 'category-a',
        userId: 'user-a',
        name: 'Remote name',
        version: 2,
      ),
    );

    final local = (await dao.getActiveCategories(database, 'user-a')).single;
    expect(accepted, isTrue);
    expect(local.name, 'Remote name');
    expect(local.version, 2);
  });
}
