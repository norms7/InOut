class SyncBatchAcknowledgement {
  const SyncBatchAcknowledgement._();

  static List<Map<String, dynamic>> parse(
    Iterable<String> expectedMutationIds,
    Map<String, dynamic> response,
  ) {
    final rawResults = response['results'];
    if (rawResults is! List) {
      throw const FormatException('Sync response has no results list.');
    }

    final expected = expectedMutationIds.toSet();
    final acknowledged = <String>{};
    final results = <Map<String, dynamic>>[];

    for (final rawResult in rawResults) {
      if (rawResult is! Map) {
        throw const FormatException(
            'Sync response contains an invalid result.');
      }

      final result = Map<String, dynamic>.from(rawResult);
      final mutationId = result['client_mutation_id'];
      final status = result['status'];
      if (mutationId is! String || status is! String) {
        throw const FormatException('Sync response result is incomplete.');
      }
      if (!expected.contains(mutationId)) {
        throw const FormatException(
          'Sync response contains an unknown mutation ID.',
        );
      }
      if (!acknowledged.add(mutationId)) {
        throw const FormatException(
          'Sync response contains a duplicate result.',
        );
      }
      if (!const {
        'applied',
        'already_applied',
        'conflict',
        'insufficient_balance',
      }.contains(status)) {
        throw FormatException('Sync response has an unknown status: $status');
      }
      results.add(result);
    }

    if (acknowledged.length != expected.length) {
      throw const FormatException('Sync response omitted mutation results.');
    }
    return results;
  }
}
