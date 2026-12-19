import 'package:flutter_test/flutter_test.dart';
import 'package:inout_finance/data_sources/local/local_database_manager.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';

class _RecordingDatabaseExecutor implements DatabaseExecutor {
  final statements = <String>[];

  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) async {
    statements.add(sql);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('upgrades an existing local database with the conflict snapshot table',
      () async {
    final db = _RecordingDatabaseExecutor();

    await LocalDatabaseManager.runMigrations(db, 1, 2);

    expect(db.statements, hasLength(2));
    expect(db.statements.first,
        contains('CREATE TABLE IF NOT EXISTS sync_conflicts'));
    expect(db.statements.first, contains('local_payload_json'));
    expect(db.statements.first, contains('remote_payload_json'));
    expect(db.statements.last, contains('idx_sync_conflicts_entity'));
  });
}
