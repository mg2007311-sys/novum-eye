import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:novum_eye/core/errors/app_failure.dart';
import 'package:novum_eye/core/network/api_client.dart';
import 'package:novum_eye/core/network/retry_policy.dart';
import 'package:novum_eye/core/security/auth_tokens.dart';
import 'package:novum_eye/core/security/secure_store.dart';
import 'package:novum_eye/core/security/token_manager.dart';

import '../support/fakes.dart';

TokenManager buildTokenManager({String access = 'access-1', String refresh = 'refresh-1'}) {
  return TokenManager(
    store: InMemorySecureStore(),
    clock: fixedClock(),
    refresher: (_) async => AuthTokens(
      accessToken: 'access-2',
      refreshToken: 'refresh-2',
      expiresAt: DateTime.utc(2026, 1, 1, 13),
    ),
  )..save(
      AuthTokens(
        accessToken: access,
        refreshToken: refresh,
        expiresAt: DateTime.utc(2026, 1, 2),
      ),
    );
}

void main() {
  test('sends the session token and decodes JSON', () async {
    late http.Request captured;
    final client = ApiClient(
      config: testConfig(),
      tokenManager: buildTokenManager(),
      client: MockClient((request) async {
        captured = request;
        return http.Response(jsonEncode(<String, dynamic>{'ok': true}), 200);
      }),
    );

    final result = await client.getJson('/v1/usage');
    expect(result['ok'], isTrue);
    expect(captured.headers['Authorization'], 'Bearer access-1');
  });

  test('retries a server failure and then succeeds', () async {
    var calls = 0;
    final client = ApiClient(
      config: testConfig(),
      tokenManager: buildTokenManager(),
      retryPolicy: const RetryPolicy(maxAttempts: 3, baseDelay: Duration(milliseconds: 1), jitter: 0),
      client: MockClient((request) async {
        calls++;
        if (calls < 3) {
          return http.Response('upstream error', 503);
        }
        return http.Response(jsonEncode(<String, dynamic>{'ok': true}), 200);
      }),
    );

    final result = await client.getJson('/v1/usage');
    expect(result['ok'], isTrue);
    expect(calls, 3);
  });

  test('does not retry a write', () async {
    var calls = 0;
    final client = ApiClient(
      config: testConfig(),
      tokenManager: buildTokenManager(),
      client: MockClient((request) async {
        calls++;
        return http.Response('nope', 500);
      }),
    );

    await expectLater(
      client.postJson('/v1/assistant/respond', body: <String, dynamic>{'text': 'hi'}),
      throwsA(isA<AppFailure>().having((failure) => failure.kind, 'kind', FailureKind.server)),
    );
    expect(calls, 1);
  });

  test('refreshes once on a 401 and repeats the request', () async {
    final tokenManager = buildTokenManager();
    final seen = <String>[];
    final client = ApiClient(
      config: testConfig(),
      tokenManager: tokenManager,
      client: MockClient((request) async {
        seen.add(request.headers['Authorization'] ?? '');
        if (seen.length == 1) {
          return http.Response('expired', 401);
        }
        return http.Response(jsonEncode(<String, dynamic>{'ok': true}), 200);
      }),
    );

    final result = await client.getJson('/v1/auth/me');
    expect(result['ok'], isTrue);
    expect(seen, <String>['Bearer access-1', 'Bearer access-2']);
  });

  test('maps a timeout to a timeout failure', () async {
    final client = ApiClient(
      config: testConfig(),
      tokenManager: buildTokenManager(),
      retryPolicy: const RetryPolicy(maxAttempts: 1),
      client: MockClient((request) async {
        await Future<void>.delayed(const Duration(seconds: 3));
        return http.Response('{}', 200);
      }),
    );

    await expectLater(
      client.getJson('/v1/usage'),
      throwsA(isA<AppFailure>().having((failure) => failure.kind, 'kind', FailureKind.timeout)),
    );
  }, timeout: const Timeout(Duration(seconds: 20)));

  test('fails without a session when authentication is required', () async {
    final emptyManager = TokenManager(
      store: InMemorySecureStore(),
      clock: fixedClock(),
      refresher: (_) async => null,
    );
    final client = ApiClient(
      config: testConfig(),
      tokenManager: emptyManager,
      client: MockClient((request) async => http.Response('{}', 200)),
    );

    await expectLater(
      client.getJson('/v1/usage'),
      throwsA(isA<AppFailure>().having((failure) => failure.kind, 'kind', FailureKind.unauthorized)),
    );
  });

  test('streams server-sent events', () async {
    final client = ApiClient(
      config: testConfig(),
      tokenManager: buildTokenManager(),
      client: MockClient.streaming((request, bodyStream) async {
        final body = Stream<List<int>>.fromIterable(<List<int>>[
          utf8.encode('event: delta\ndata: {"text":"hi"}\n\n'),
          utf8.encode('event: done\ndata: {}\n\n'),
        ]);
        return http.StreamedResponse(body, 200);
      }),
    );

    final events = await client.postSse('/v1/assistant/respond', body: <String, dynamic>{'text': 'hello'}).toList();
    expect(events.map((event) => event.event), <String>['delta', 'done']);
  });

  test('turns a rejected stream into a failure before reading it', () async {
    final client = ApiClient(
      config: testConfig(),
      tokenManager: buildTokenManager(),
      client: MockClient((request) async => http.Response('{"error":"quota"}', 429)),
    );

    await expectLater(
      client.postSse('/v1/assistant/respond', body: <String, dynamic>{}).toList(),
      throwsA(isA<AppFailure>().having((failure) => failure.kind, 'kind', FailureKind.rateLimited)),
    );
  });
}
