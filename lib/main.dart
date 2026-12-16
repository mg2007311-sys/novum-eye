import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'core/config/app_config.dart';
import 'core/logging/app_logger.dart';
import 'core/providers.dart';
import 'core/security/auth_tokens.dart';
import 'core/security/token_manager.dart';
import 'features/auth/presentation/auth_controller.dart';

/// Start-up.
///
/// Three things happen before the first frame: the build configuration is
/// checked (so a release cannot ship with the simulator or an insecure URL),
/// uncaught errors are logged in redacted form, and the token refresher is
/// connected to the auth API. Nothing here reads a secret: the app holds none.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final logger = AppLogger.instance;

  final config = AppConfig.fromEnvironment();
  config.assertValid();

  FlutterError.onError = (details) {
    logger.error(
      'Flutter error: ${details.exceptionAsString()}',
      name: 'app',
      stackTrace: details.stack,
    );
    FlutterError.presentError(details);
  };

  runZonedGuarded(
    () {
      runApp(
        ProviderScope(
          overrides: [
            appConfigProvider.overrideWithValue(config),
            tokenRefreshDelegateProvider.overrideWith((ref) => _AuthTokenRefresh(ref)),
          ],
          child: const NovumApp(),
        ),
      );
    },
    (error, stackTrace) {
      logger.error('Uncaught error', name: 'app', error: error, stackTrace: stackTrace);
    },
  );
}

/// Lets the session layer refresh a token without knowing about the auth API.
class _AuthTokenRefresh implements TokenRefreshDelegate {
  _AuthTokenRefresh(this._ref);

  final Ref _ref;

  @override
  Future<AuthTokens?> refresh(String refreshToken) => _ref.read(authApiProvider).refresh(refreshToken);
}
