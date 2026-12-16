import 'package:flutter_test/flutter_test.dart';
import 'package:novum_eye/core/platform/clock.dart';
import 'package:novum_eye/core/security/auth_tokens.dart';
import 'package:novum_eye/core/security/secure_store.dart';
import 'package:novum_eye/core/security/token_manager.dart';

import '../support/fakes.dart';

AuthTokens tokensExpiringIn(Duration duration, {String suffix = '1'}) {
  return AuthTokens(
    accessToken: 'access-$suffix',
    refreshToken: 'refresh-$suffix',
    expiresAt: DateTime.utc(2026, 1, 1, 12).add(duration),
  );
}

void main() {
  late InMemorySecureStore store;
  late FixedClock clock;

  setUp(() {
    store = InMemorySecureStore();
    clock = fixedClock();
  });

  test('saves, reads and clears a session', () async {
    final manager = TokenManager(store: store, clock: clock, refresher: (_) async => null);
    await manager.save(tokensExpiringIn(const Duration(hours: 1)));

    final read = await manager.read();
    expect(read?.accessToken, 'access-1');
    expect(await manager.accessToken(), 'access-1');

    await manager.clear();
    expect(await manager.read(), isNull);
    expect(await manager.accessToken(), isNull);
  });

  test('refreshes an expired token before returning it', () async {
    var calls = 0;
    final manager = TokenManager(
      store: store,
      clock: clock,
      refresher: (refreshToken) async {
        calls++;
        return tokensExpiringIn(const Duration(hours: 1), suffix: '2');
      },
    );
    await manager.save(tokensExpiringIn(const Duration(seconds: 10)));

    expect(await manager.accessToken(), 'access-2');
    expect(calls, 1);
  });

  test('refreshes once when several callers ask at the same time', () async {
    var calls = 0;
    final manager = TokenManager(
      store: store,
      clock: clock,
      refresher: (refreshToken) async {
        calls++;
        await Future<void>.delayed(const Duration(milliseconds: 20));
        return tokensExpiringIn(const Duration(hours: 1), suffix: '2');
      },
    );
    await manager.save(tokensExpiringIn(Duration.zero));

    final results = await Future.wait(<Future<String?>>[
      manager.accessToken(),
      manager.accessToken(),
      manager.accessToken(),
    ]);

    expect(results, <String>['access-2', 'access-2', 'access-2']);
    expect(calls, 1);
  });

  test('clears the session when a refresh is rejected', () async {
    final manager = TokenManager(store: store, clock: clock, refresher: (_) async => null);
    await manager.save(tokensExpiringIn(Duration.zero));

    expect(await manager.accessToken(), isNull);
    expect(await manager.read(), isNull);
  });

  test('clears the session when a refresh throws', () async {
    final manager = TokenManager(
      store: store,
      clock: clock,
      refresher: (_) async => throw StateError('network down'),
    );
    await manager.save(tokensExpiringIn(Duration.zero));

    expect(await manager.accessToken(), isNull);
    expect(store.snapshot, isEmpty);
  });

  test('restores a valid session without refreshing', () async {
    var calls = 0;
    final manager = TokenManager(
      store: store,
      clock: clock,
      refresher: (_) async {
        calls++;
        return tokensExpiringIn(const Duration(hours: 1), suffix: '2');
      },
    );
    await manager.save(tokensExpiringIn(const Duration(hours: 1)));

    final restored = await manager.restore();
    expect(restored?.accessToken, 'access-1');
    expect(calls, 0);
  });

  test('fingerprints a session without exposing the token', () async {
    final manager = TokenManager(store: store, clock: clock, refresher: (_) async => null);
    final fingerprint = manager.sessionFingerprint(tokensExpiringIn(const Duration(hours: 1)));
    expect(fingerprint, hasLength(8));
    expect(fingerprint, isNot(contains('refresh')));
  });
}
