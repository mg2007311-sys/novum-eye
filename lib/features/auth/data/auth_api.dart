import '../../../core/errors/app_failure.dart';
import '../../../core/network/api_client.dart';
import '../../../core/security/auth_tokens.dart';
import '../domain/auth_session.dart';

/// The auth endpoints, and nothing else. No token is ever stored here; that is
/// the repository's job, through secure storage.
class AuthApi {
  AuthApi({required ApiClient client}) : _client = client;

  final ApiClient _client;

  Future<AuthTokens> signIn({required String email, required String password}) async {
    final response = await _client.postJson(
      '/v1/auth/login',
      body: <String, dynamic>{'email': email.trim().toLowerCase(), 'password': password},
      authenticated: false,
    );
    return _tokensFrom(response);
  }

  Future<AuthTokens?> refresh(String refreshToken) async {
    try {
      final response = await _client.postJson(
        '/v1/auth/refresh',
        body: <String, dynamic>{'refresh_token': refreshToken},
        authenticated: false,
      );
      return _tokensFrom(response);
    } on AppFailure catch (failure) {
      if (failure.requiresSignIn || failure.kind == FailureKind.validation) {
        return null;
      }
      rethrow;
    }
  }

  Future<AuthUser> me() async {
    final response = await _client.getJson('/v1/auth/me');
    final user = response['user'];
    if (user is! Map<String, dynamic>) {
      throw const AppFailure(
        kind: FailureKind.server,
        message: 'Your profile could not be loaded.',
        code: 'user_missing',
      );
    }
    return AuthUser.fromJson(user);
  }

  Future<void> logout(String refreshToken) async {
    await _client.postJson(
      '/v1/auth/logout',
      body: <String, dynamic>{'refresh_token': refreshToken},
      authenticated: true,
    );
  }

  Future<void> deleteAccount() async {
    await _client.deleteJson('/v1/account');
  }

  AuthTokens _tokensFrom(Map<String, dynamic> response) {
    try {
      return AuthTokens.fromJson(response);
    } on FormatException catch (error) {
      throw AppFailure.fromException(error).withMessage('Sign-in could not be completed. Try again.');
    }
  }
}
