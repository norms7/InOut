import 'package:flutter_test/flutter_test.dart';
import 'package:inout_finance/data_sources/remote/sync_remote_api.dart';

void main() {
  group('SyncRemoteApi server watermark', () {
    test('normalizes the returned server time to UTC', () {
      expect(
        SyncRemoteApi.parseServerTimeUtc({
          'server_time': '2026-12-19T12:00:00Z',
        }),
        '2026-12-19T12:00:00.000Z',
      );
    });

    test('rejects a response without a valid server time', () {
      expect(
        () => SyncRemoteApi.parseServerTimeUtc(const {}),
        throwsFormatException,
      );
      expect(
        () => SyncRemoteApi.parseServerTimeUtc({
          'server_time': 'not-a-timestamp',
        }),
        throwsFormatException,
      );
      expect(
        () => SyncRemoteApi.parseServerTimeUtc({
          'server_time': '2026-12-19T12:00:00',
        }),
        throwsFormatException,
      );
    });
  });
}
