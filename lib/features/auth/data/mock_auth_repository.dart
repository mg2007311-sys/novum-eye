import '../../../core/security/auth_tokens.dart';
import '../../../core/platform/clock.dart';
import '../domain/auth_repository.dart';
import '../domain/auth_session.dart';

/// A stand-in for the backend during development.
///
/// It validates exactly like the real service, returns a session shaped like the
/// real one and expires tokens on a timer, so the refresh path is exercised
/// before the API exists. It is only selected when the build says
/// `MOCK_BACKEND=true`, and a production build refuses to start with it.
class MockAuthRepository implements AuthRepository {
  MockAuthRepository({Clock clock = const SystemClock(), this.tokenLifetime = const Duration(hours: 1)})
      : _clock = clock;

  final Clock _clock;
  final Duration tokenLifetime;

  AuthUser? _user;
  int _tokenCounter = 0;

  @override
  Future<AuthUser> signIn({required String email, required String password}) async {
    final emailFailure = CredentialRules.validateEmail(email);
    if (emailFailure != null) {
      throw emailFailure;
    }
    final passwordFailure = CredentialRules.validatePassword(password);
    if (passwordFailure != null) {
      throw passwordFailure;
    }
    await Future<void>.delayed(const Duration(milliseconds: 350));
    _user = AuthUser(
      id: 'demo-user',
      email: email.trim().toLowerCase(),
      displayName: email.split('@').first,
    );
    return _user!;
  }

  @override
  Future<AuthUser?> restore() async => _user;

  @override
  Future<void> signOut() async {
    _user = null;
  }

  @override
  Future<void> deleteAccount() async {
    _user = null;
  }

  @override
  Future<AuthTokens?> refresh(String refreshToken) async {
    if (_user == null) {
      return null;
    }
    _tokenCounter++;
    return AuthTokens(
      accessToken: 'demo-access-$_tokenCounter',
      refreshToken: 'demo-refresh-$_tokenCounter',
      expiresAt: _clock.now().add(tokenLifetime),
    );
  }
}
