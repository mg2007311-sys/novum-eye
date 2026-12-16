import '../../../core/logging/app_logger.dart';
import '../../../core/security/auth_tokens.dart';
import '../../../core/security/token_manager.dart';
import '../domain/auth_repository.dart';
import '../domain/auth_session.dart';
import 'auth_api.dart';

/// Signs a person in, keeps the session on the device and ends it cleanly.
class AuthRepositoryImpl implements AuthRepository {
  AuthRepositoryImpl({
    required AuthApi api,
    required TokenManager tokenManager,
    AppLogger? logger,
  })  : _api = api,
        _tokenManager = tokenManager,
        _logger = logger ?? AppLogger.instance;

  final AuthApi _api;
  final TokenManager _tokenManager;
  final AppLogger _logger;

  @override
  Future<AuthUser> signIn({required String email, required String password}) async {
    final tokens = await _api.signIn(email: email, password: password);
    await _tokenManager.save(tokens);
    final user = await _api.me();
    _logger.info('Signed in', name: 'auth');
    return user;
  }

  @override
  Future<AuthUser?> restore() async {
    final tokens = await _tokenManager.restore();
    if (tokens == null) {
      return null;
    }
    return _api.me();
  }

  @override
  Future<void> signOut() async {
    final tokens = await _tokenManager.read();
    if (tokens != null) {
      try {
        await _api.logout(tokens.refreshToken);
      } on Object catch (error) {
        // A failed server-side logout must not keep a person signed in on the
        // device, so the local session is cleared either way.
        _logger.warning('Server logout failed; clearing locally', name: 'auth', error: error);
      }
    }
    await _tokenManager.clear();
  }

  @override
  Future<void> deleteAccount() async {
    await _api.deleteAccount();
    await _tokenManager.clear();
  }

  @override
  Future<AuthTokens?> refresh(String refreshToken) => _api.refresh(refreshToken);
}
