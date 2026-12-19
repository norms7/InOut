import 'package:flutter_test/flutter_test.dart';
import 'package:inout_finance/sync/sync_batch_acknowledgement.dart';

void main() {
  group('SyncBatchAcknowledgement.parse', () {
    test('accepts confirmed results and version conflicts', () {
      expect(
        SyncBatchAcknowledgement.parse(
          ['mutation-1', 'mutation-2'],
          {
            'results': [
              {'client_mutation_id': 'mutation-1', 'status': 'applied'},
              {
                'client_mutation_id': 'mutation-2',
                'status': 'conflict',
                'server_version': 2,
                'server_transaction': {'id': 'transaction-2'},
              },
            ],
          },
        ),
        hasLength(2),
      );
    });

    test('rejects a response that omits a mutation', () {
      expect(
        () => SyncBatchAcknowledgement.parse(
          ['mutation-1', 'mutation-2'],
          {
            'results': [
              {'client_mutation_id': 'mutation-1', 'status': 'applied'},
            ],
          },
        ),
        throwsFormatException,
      );
    });

    test('rejects duplicate or unrecognized mutation results', () {
      expect(
        () => SyncBatchAcknowledgement.parse(
          ['mutation-1'],
          {
            'results': [
              {'client_mutation_id': 'mutation-1', 'status': 'applied'},
              {
                'client_mutation_id': 'mutation-1',
                'status': 'already_applied',
              },
            ],
          },
        ),
        throwsFormatException,
      );
      expect(
        () => SyncBatchAcknowledgement.parse(
          ['mutation-1'],
          {
            'results': [
              {'client_mutation_id': 'other-mutation', 'status': 'applied'},
            ],
          },
        ),
        throwsFormatException,
      );
    });

    test('rejects unrecognized server result statuses', () {
      expect(
        () => SyncBatchAcknowledgement.parse(
          ['mutation-1'],
          {
            'results': [
              {'client_mutation_id': 'mutation-1', 'status': 'unknown'},
            ],
          },
        ),
        throwsFormatException,
      );
    });

    test('accepts explicit insufficient-balance rejections', () {
      expect(
        SyncBatchAcknowledgement.parse(
          ['mutation-1'],
          {
            'results': [
              {
                'client_mutation_id': 'mutation-1',
                'status': 'insufficient_balance',
              },
            ],
          },
        ),
        hasLength(1),
      );
    });
  });
}
