import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'config/app_config.dart';
import 'logging/app_logger.dart';
import 'network/api_client.dart';
import 'platform/clock.dart';
import 'security/permission_service.dart';
import 'security/secure_store.dart';
import 'security/token_manager.dart';
import 'utils/ids.dart';

/// Build-time configuration. Read once; a build never changes it at runtime.
final appConfigProvider = Provider<AppConfig>((ref) => AppConfig.fromEnvironment());

final appLoggerProvider = Provider<AppLogger>((ref) => AppLogger.instance);

final clockProvider = Provider<Clock>((ref) => const SystemClock());

final idGeneratorProvider = Provider<IdGenerator>((ref) => IdGenerator());

final permissionServiceProvider = Provider<PermissionService>((ref) {
  final config = ref.watch(appConfigProvider);
  return config.useMockGlasses ? const GrantingPermissionService() : const DevicePermissionService();
});

/// Credentials live in the platform keystore, never in shared preferences.
///
/// A browser has no keystore: `flutter_secure_storage` on the web is encrypted
/// localStorage, which any script on the origin can reach once the key is in
/// memory. So a web build keeps the session in memory only and asks the person
/// to sign in again when the tab is closed.
final secureStoreProvider = Provider<SecureStore>(
  (ref) => kIsWeb ? InMemorySecureStore() : PlatformSecureStore(),
);

final httpClientProvider = Provider<http.Client>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return client;
});

/// Replaced at start-up by the auth feature's API, so a refresh can happen
/// without the session layer knowing what a login endpoint is.
final tokenRefreshDelegateProvider =
    Provider<TokenRefreshDelegate>((ref) => const NoTokenRefresh());

/// The session owner. Reads and writes tokens through secure storage only.
final tokenManagerProvider = Provider<TokenManager>((ref) {
  return TokenManager(
    store: ref.watch(secureStoreProvider),
    clock: ref.watch(clockProvider),
    refresher: (refreshToken) => ref.read(tokenRefreshDelegateProvider).refresh(refreshToken),
    logger: ref.watch(appLoggerProvider),
  );
});

/// Every network call goes through this client. Screens never build requests.
final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient(
    config: ref.watch(appConfigProvider),
    client: ref.watch(httpClientProvider),
    tokenManager: ref.watch(tokenManagerProvider),
    logger: ref.watch(appLoggerProvider),
  );
});
