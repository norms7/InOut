class AppConstants {
  AppConstants._();

  static const int localDbSchemaVersion = 1;
  static const int offlineGraceDays = 14;
  static const int minBudgetLimitCentavos = 50000; // ₱500.00
  static const int syncBatchSize = 50;
  static const int maxSyncRetries = 8;
  static const Duration baseBackoff = Duration(seconds: 2);
  static const Duration maxBackoff = Duration(minutes: 15);
  static const Duration connectivityTimeout = Duration(seconds: 4);
}
