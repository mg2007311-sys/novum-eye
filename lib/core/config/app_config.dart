import 'package:flutter/foundation.dart';

/// Which build of the app this is. Used to refuse unsafe settings in release.
enum AppEnvironment { development, staging, production }

/// Everything the app needs to know about where it runs.
///
/// Values arrive at build time through `--dart-define`, never from a committed
/// file and never from code. Nothing here is a secret: the app holds no API
/// keys, because every model call goes through the Novum backend.
@immutable
class AppConfig {
  const AppConfig({
    required this.environment,
    required this.apiBaseUrl,
    required this.requestTimeout,
    required this.streamIdleTimeout,
    required this.maxAttempts,
    required this.useMockGlasses,
    required this.useMockBackend,
    required this.appName,
  });

  /// Reads the build-time configuration and applies safe development defaults.
  factory AppConfig.fromEnvironment() {
    const environmentName = String.fromEnvironment('APP_ENV', defaultValue: 'development');
    const apiBaseUrl = String.fromEnvironment(
      'API_BASE_URL',
      defaultValue: 'https://api.novum.example',
    );
    const useMockGlasses = bool.fromEnvironment('MOCK_GLASSES', defaultValue: true);
    const useMockBackend = bool.fromEnvironment('MOCK_BACKEND', defaultValue: true);

    final environment = AppEnvironment.values.firstWhere(
      (candidate) => candidate.name == environmentName,
      orElse: () => AppEnvironment.development,
    );

    return AppConfig(
      environment: environment,
      apiBaseUrl: apiBaseUrl,
      requestTimeout: const Duration(seconds: 20),
      streamIdleTimeout: const Duration(seconds: 30),
      maxAttempts: 3,
      useMockGlasses: useMockGlasses,
      useMockBackend: useMockBackend,
      appName: 'Novum Eye',
    );
  }

  final AppEnvironment environment;
  final String apiBaseUrl;
  final Duration requestTimeout;
  final Duration streamIdleTimeout;
  final int maxAttempts;
  final bool useMockGlasses;
  final bool useMockBackend;
  final String appName;

  bool get isProduction => environment == AppEnvironment.production;

  /// Throws when the build is configured in a way that would ship an insecure
  /// or unusable app. Called once during start-up, before any screen loads.
  void assertValid() {
    final uri = Uri.tryParse(apiBaseUrl);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      throw StateError('API_BASE_URL is not a valid absolute URL.');
    }
    final isSecure = uri.scheme == 'https' || uri.scheme == 'wss';
    final isLoopback = uri.host == 'localhost' || uri.host == '127.0.0.1';
    if (!isSecure && !isLoopback) {
      throw StateError('Model calls must travel over HTTPS. Insecure endpoints are only allowed on loopback.');
    }
    if (isProduction && (useMockBackend || useMockGlasses)) {
      throw StateError('Production builds cannot run against the simulator or the mock backend.');
    }
  }

  Uri endpoint(String path) {
    final normalized = path.startsWith('/') ? path : '/$path';
    return Uri.parse('$apiBaseUrl$normalized');
  }
}
