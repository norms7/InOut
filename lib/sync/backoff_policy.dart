import 'dart:math';

import '../config/app_constants.dart';

class BackoffPolicy {
  final Random _random;

  BackoffPolicy({Random? random}) : _random = random ?? Random();

  Duration nextDelay(int retryCount) {
    final safeRetry = retryCount.clamp(0, 12);
    final expSeconds =
        AppConstants.baseBackoff.inSeconds * (1 << safeRetry);
    final cappedSeconds =
        min(AppConstants.maxBackoff.inSeconds, expSeconds);
    final jitterMs = _random.nextInt(750);
    return Duration(seconds: cappedSeconds, milliseconds: jitterMs);
  }

  DateTime nextRetryTimeUtc(int retryCount, {DateTime? nowUtc}) {
    final base = (nowUtc ?? DateTime.now().toUtc());
    return base.add(nextDelay(retryCount));
  }

  bool isExhausted(int retryCount) => retryCount >= AppConstants.maxSyncRetries;
}
