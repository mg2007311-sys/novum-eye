import 'package:flutter_test/flutter_test.dart';
import 'package:novum_eye/core/logging/app_logger.dart';

void main() {
  final logger = AppLogger(minimumLevel: LogLevel.debug);

  test('removes a bearer token', () {
    final redacted = logger.redact('Authorization: Bearer eyJhbGciOiJIUzI1NiJ9.payload.signature');
    expect(redacted, isNot(contains('payload')));
    expect(redacted, contains('[redacted'));
  });

  test('removes an email address', () {
    expect(logger.redact('user someone@example.com failed'), isNot(contains('gmail.com')));
  });

  test('removes a jwt', () {
    final token = 'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.dozjgNryP4J3jVmNHl0w5N_XgL0n3I9PlFUP0THsR8U';
    expect(logger.redact('token=$token'), isNot(contains('eyJhbGciOiJIUzI1NiJ9')));
  });

  test('removes a long base64 blob', () {
    final blob = 'A' * 120;
    expect(logger.redact('image=$blob'), isNot(contains(blob)));
  });

  test('keeps ordinary text readable', () {
    expect(logger.redact('Connected to the glasses'), 'Connected to the glasses');
  });
}
