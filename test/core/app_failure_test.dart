import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:novum_eye/core/errors/app_failure.dart';

void main() {
  group('AppFailure.fromHttpStatus', () {
    test('maps a 401 to a sign-in failure', () {
      final failure = AppFailure.fromHttpStatus(401);
      expect(failure.kind, FailureKind.unauthorized);
      expect(failure.requiresSignIn, isTrue);
      expect(failure.isRetryable, isFalse);
    });

    test('treats a 5xx as retryable', () {
      final failure = AppFailure.fromHttpStatus(503);
      expect(failure.kind, FailureKind.server);
      expect(failure.isRetryable, isTrue);
      expect(failure.code, 'http_503');
    });

    test('keeps a short plain server message', () {
      final failure = AppFailure.fromHttpStatus(422, serverMessage: 'That email is already registered.');
      expect(failure.kind, FailureKind.validation);
      expect(failure.message, 'That email is already registered.');
    });

    test('drops a JSON body instead of showing it', () {
      final failure = AppFailure.fromHttpStatus(400, serverMessage: '{"error":"bad_request","trace":"abc"}');
      expect(failure.message, isNot(contains('bad_request')));
      expect(failure.message, contains('Check the details'));
    });

    test('drops an HTML body', () {
      final failure = AppFailure.fromHttpStatus(400, serverMessage: '<html>bad</html>');
      expect(failure.message, isNot(contains('html')));
    });

    test('drops an over-long message', () {
      final failure = AppFailure.fromHttpStatus(400, serverMessage: 'x' * 400);
      expect(failure.message.length, lessThan(160));
    });
  });

  group('AppFailure.fromException', () {
    test('maps a timeout', () {
      final failure = AppFailure.fromException(TimeoutException('slow'));
      expect(failure.kind, FailureKind.timeout);
      expect(failure.isRetryable, isTrue);
    });

    test('maps a socket error', () {
      final failure = AppFailure.fromException(const SocketException('no route'));
      expect(failure.kind, FailureKind.network);
    });

    test('maps a file system error', () {
      final failure = AppFailure.fromException(const FileSystemException('denied'));
      expect(failure.kind, FailureKind.storage);
      expect(failure.isRetryable, isFalse);
    });

    test('passes an AppFailure through unchanged', () {
      const original = AppFailure(kind: FailureKind.permission, message: 'Allow the microphone.');
      expect(AppFailure.fromException(original), same(original));
    });
  });
}
