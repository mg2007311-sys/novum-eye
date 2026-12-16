import 'dart:convert';

import '../logging/app_logger.dart';
import '../platform/clock.dart';
import 'auth_tokens.dart';
import 'secure_store.dart';

typedef TokenRefresher = Future<AuthTokens?> Function(String refreshToken);

/// The auth feature supplies the real implementation at start-up, which keeps
/// the session layer free of any dependency on a feature.
abstract class TokenRefreshDelegate {
  Future<AuthTokens?> refresh(String refreshToken);
}

/// Used until the app wires the real delegate, and in tests that never refresh.
class NoTokenRefresh implements TokenRefreshDelegate {
  const NoTokenRefresh();

  @override
  Future<AuthTokens?> refresh(String refreshToken) async => null;
}

/// Owns the signed-in session.
///
/// It reads and writes tokens through [SecureStore], refreshes them once even
/// when several requests ask at the same time, and clears them when a refresh
/// is rejected so the app cannot get stuck retrying a dead session.
class TokenManager {
  TokenManager({
    required SecureStore store,
    required Clock clock,
    required TokenRefresher refresher,
    AppLogger? logger,
  })  : _store = store,
        _clock = clock,
        _refresher = refresher,
        _logger = logger ?? AppLogger.instance;

  static const String _accessKey = 'novum.auth.access';
  static const String _refreshKey = 'novum.auth.refresh';
  static const String _expiryKey = 'novum.auth.expires';

  final SecureStore _store;
  final Clock _clock;
  final TokenRefresher _refresher;
  final AppLogger _logger;

  Future<AuthTokens?>? _inFlightRefresh;

  Future<AuthTokens?> read() async {
    final access = await _store.read(_accessKey);
    final refresh = await _store.read(_refreshKey);
    final expiry = await _store.read(_expiryKey);
    if (access == null || refresh == null || expiry == null) {
      return null;
    }
    final parsed = DateTime.tryParse(expiry);
    if (parsed == null) {
      await clear();
      return null;
    }
    return AuthTokens(accessToken: access, refreshToken: refresh, expiresAt: parsed.toUtc());
  }

  Future<void> save(AuthTokens tokens) async {
    await _store.write(_accessKey, tokens.accessToken);
    await _store.write(_refreshKey, tokens.refreshToken);
    await _store.write(_expiryKey, tokens.expiresAt.toUtc().toIso8601String());
  }

  Future<void> clear() async {
    await _store.delete(_accessKey);
    await _store.delete(_refreshKey);
    await _store.delete(_expiryKey);
  }

  /// Returns a usable access token, refreshing it first when it is close to
  /// expiry. Returns null when there is no session.
  Future<String?> accessToken() async {
    final tokens = await read();
    if (tokens == null) {
      return null;
    }
    if (!tokens.isExpiredAt(_clock.now())) {
      return tokens.accessToken;
    }
    final refreshed = await refreshNow();
    return refreshed?.accessToken;
  }

  /// Refreshes the session once, however many callers ask concurrently.
  Future<AuthTokens?> refreshNow() {
    final existing = _inFlightRefresh;
    if (existing != null) {
      return existing;
    }
    final future = _refresh();
    _inFlightRefresh = future;
    return future.whenComplete(() {
      _inFlightRefresh = null;
    });
  }

  Future<AuthTokens?> _refresh() async {
    final tokens = await read();
    if (tokens == null) {
      return null;
    }
    try {
      final refreshed = await _refresher(tokens.refreshToken);
      if (refreshed == null) {
        await clear();
        return null;
      }
      await save(refreshed);
      return refreshed;
    } on Object catch (error) {
      _logger.warning('Session refresh failed; signing out.', name: 'auth', error: error);
      await clear();
      return null;
    }
  }

  /// Restores a session from secure storage during start-up.
  Future<AuthTokens?> restore() async {
    final tokens = await read();
    if (tokens == null) {
      return null;
    }
    if (tokens.isExpiredAt(_clock.now())) {
      return refreshNow();
    }
    return tokens;
  }

  /// A compact, non-reversible fingerprint used in logs to correlate sessions
  /// without recording a token.
  String sessionFingerprint(AuthTokens tokens) {
    final source = utf8.encode(tokens.refreshToken);
    var hash = 0x811c9dc5;
    for (final byte in source) {
      hash = (hash ^ byte) * 0x01000193 & 0xFFFFFFFF;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }
}
