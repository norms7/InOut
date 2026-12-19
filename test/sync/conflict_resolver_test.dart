import 'package:flutter_test/flutter_test.dart';
import 'package:inout_finance/models/sync_mutation_model.dart';
import 'package:inout_finance/sync/conflict_resolver.dart';

void main() {
  group('ConflictResolver', () {
    final resolver = ConflictResolver();

    test('keeps unsynchronized local changes over a remote snapshot', () {
      expect(
        resolver.shouldAcceptRemoteRecord(
          localSyncStatus: LocalSyncStatus.pending,
          localVersion: 1,
          localUpdatedAtIso: '2026-12-01T00:00:00Z',
          remoteVersion: 2,
          remoteUpdatedAtIso: '2026-12-02T00:00:00Z',
        ),
        isFalse,
      );
    });

    test('accepts a newer remote version only when local state is clean', () {
      expect(
        resolver.shouldAcceptRemoteRecord(
          localSyncStatus: LocalSyncStatus.synced,
          localVersion: 1,
          localUpdatedAtIso: '2026-12-01T00:00:00Z',
          remoteVersion: 2,
          remoteUpdatedAtIso: '2026-12-02T00:00:00Z',
        ),
        isTrue,
      );
      expect(
        resolver.shouldAcceptRemoteRecord(
          localSyncStatus: LocalSyncStatus.synced,
          localVersion: 2,
          localUpdatedAtIso: '2026-12-02T00:00:00Z',
          remoteVersion: 1,
          remoteUpdatedAtIso: '2026-12-01T00:00:00Z',
        ),
        isFalse,
      );
    });
  });
}
