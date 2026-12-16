import 'package:flutter_test/flutter_test.dart';
import 'package:novum_eye/core/errors/app_failure.dart';
import 'package:novum_eye/core/network/retry_policy.dart';

void main() {
  const policy = RetryPolicy(
    maxAttempts: 3,
    baseDelay: Duration(milliseconds: 100),
    maxDelay: Duration(seconds: 1),
    jitter: 0,
  );

  test('retries a network failure until the attempt budget runs out', () {
    const failure = AppFailure(kind: FailureKind.network, message: 'offline');
    expect(policy.shouldRetry(failure, 1), isTrue);
    expect(policy.shouldRetry(failure, 2), isTrue);
    expect(policy.shouldRetry(failure, 3), isFalse);
  });

  test('never retries a validation failure', () {
    const failure = AppFailure(kind: FailureKind.validation, message: 'bad input');
    expect(policy.shouldRetry(failure, 1), isFalse);
  });

  test('grows the delay exponentially and caps it', () {
    expect(policy.delayForAttempt(1), const Duration(milliseconds: 100));
    expect(policy.delayForAttempt(2), const Duration(milliseconds: 200));
    expect(policy.delayForAttempt(3), const Duration(milliseconds: 400));
    expect(policy.delayForAttempt(9), const Duration(seconds: 1));
  });

  test('jitter stays inside the allowed band', () {
    const jittered = RetryPolicy(
      baseDelay: Duration(milliseconds: 100),
      maxDelay: Duration(seconds: 1),
      jitter: 0.5,
    );
    for (var attempt = 0; attempt < 20; attempt++) {
      final delay = jittered.delayForAttempt(2);
      expect(delay.inMilliseconds, inInclusiveRange(100, 300));
    }
  });
}
