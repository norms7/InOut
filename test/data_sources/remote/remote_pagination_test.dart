import 'package:flutter_test/flutter_test.dart';
import 'package:inout_finance/data_sources/remote/remote_pagination.dart';

void main() {
  group('RemotePagination.fetchAllRows', () {
    test('walks every stable ID page without a 1000-row cap', () async {
      final allRows = List<Map<String, dynamic>>.generate(
        RemotePagination.pageSize * 2 + 17,
        (index) => {'id': 'id-${index.toString().padLeft(5, '0')}'},
      );
      final cursors = <String?>[];

      final rows = await RemotePagination.fetchAllRows((afterId) async {
        cursors.add(afterId);
        final start = afterId == null
            ? 0
            : allRows.indexWhere((row) => row['id'] == afterId) + 1;
        return allRows.skip(start).take(RemotePagination.pageSize).toList();
      });

      expect(rows, allRows);
      expect(cursors.length, 3);
      expect(cursors.first, isNull);
      expect(cursors[1], allRows[RemotePagination.pageSize - 1]['id']);
      expect(cursors[2], allRows[RemotePagination.pageSize * 2 - 1]['id']);
    });

    test('fails instead of looping on a non-advancing page cursor', () async {
      final repeatedPage = List<Map<String, dynamic>>.generate(
        RemotePagination.pageSize,
        (index) => {'id': 'id-${index.toString().padLeft(5, '0')}'},
      );

      await expectLater(
        RemotePagination.fetchAllRows((_) async => repeatedPage),
        throwsA(isA<FormatException>()),
      );
    });
  });
}
