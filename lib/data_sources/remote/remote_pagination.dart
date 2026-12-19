typedef RemotePageFetcher = Future<List<Map<String, dynamic>>> Function(
  String? afterId,
);

class RemotePagination {
  RemotePagination._();

  static const int pageSize = 500;

  static Future<List<Map<String, dynamic>>> fetchAllRows(
    RemotePageFetcher fetchPage,
  ) async {
    final rows = <Map<String, dynamic>>[];
    String? afterId;

    while (true) {
      final page = await fetchPage(afterId);
      rows.addAll(page);
      if (page.length < pageSize) return rows;

      final nextId = page.last['id'];
      if (nextId is! String ||
          (afterId != null && nextId.compareTo(afterId) <= 0)) {
        throw const FormatException(
          'Remote sync page did not provide a valid advancing record ID.',
        );
      }
      afterId = nextId;
    }
  }
}
