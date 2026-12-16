import 'dart:math';

import '../errors/app_failure.dart';

/// Decides whether a failed call is worth trying again, and how long to wait.
///
/// Only idempotent work is retried: a read, a status check, a model request
/// that has not started a stream. Writes that spend money or change state are
/// never retried automatically. The delay grows exponentially and carries
/// jitter so a fleet of clients does not retry in lockstep.
class RetryPolicy {
  const RetryPolicy({
    this.maxAttempts = 3,
    this.baseDelay = const Duration(milliseconds: 400),
    this.maxDelay = const Duration(seconds: 8),
    this.jitter = 0.2,
  });

  final int maxAttempts;
  final Duration baseDelay;
  final Duration maxDelay;

  /// Fraction of the delay that is randomised, between 0 and 1.
  final double jitter;

  bool shouldRetry(AppFailure failure, int attempt) {
    if (attempt >= maxAttempts) {
      return false;
    }
    return failure.isRetryable;
  }

  /// The wait before attempt [attempt] (1-based). The first retry waits about
  /// [baseDelay], the second twice that, and so on up to [maxDelay].
  Duration delayForAttempt(int attempt, {Random? random}) {
    final exponent = (attempt - 1).clamp(0, 8);
    final raw = baseDelay.inMilliseconds * (1 << exponent);
    final capped = raw > maxDelay.inMilliseconds ? maxDelay.inMilliseconds : raw;
    if (jitter <= 0) {
      return Duration(milliseconds: capped);
    }
    final source = random ?? Random();
    final spread = (capped * jitter).round();
    if (spread <= 0) {
      return Duration(milliseconds: capped);
    }
    final offset = source.nextInt(spread * 2 + 1) - spread;
    final withJitter = (capped + offset).clamp(0, maxDelay.inMilliseconds);
    return Duration(milliseconds: withJitter);
  }
}
