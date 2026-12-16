import '../../../core/errors/app_failure.dart';
import '../../../core/security/auth_tokens.dart';
import 'auth_session.dart';

/// Everything the app can do about identity.
///
/// Implementations own token storage: a successful sign-in is only complete
/// once the tokens are written to secure storage, and a sign-out is only
/// complete once they are gone.
abstract class AuthRepository {
  Future<AuthUser> signIn({required String email, required String password});

  /// Restores the session saved on this device, refreshing it if needed.
  Future<AuthUser?> restore();

  Future<void> signOut();

  Future<void> deleteAccount();

  /// Exposed for the token manager, which refreshes without a user present.
  Future<AuthTokens?> refresh(String refreshToken);
}

/// Validation shared by the form and the repository, so the two can never
/// disagree about what a valid credential looks like.
class CredentialRules {
  const CredentialRules._();

  static final RegExp _emailPattern = RegExp(r'^[\w.+-]+@[\w-]+\.[\w.-]{2,}$');

  static AppFailure? validateEmail(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      return const AppFailure(kind: FailureKind.validation, message: 'Enter your email address.');
    }
    if (!_emailPattern.hasMatch(trimmed) || trimmed.length > 254) {
      return const AppFailure(kind: FailureKind.validation, message: 'That email address does not look right.');
    }
    return null;
  }

  static AppFailure? validatePassword(String value) {
    if (value.isEmpty) {
      return const AppFailure(kind: FailureKind.validation, message: 'Enter your password.');
    }
    if (value.length < 8) {
      return const AppFailure(kind: FailureKind.validation, message: 'Passwords are at least 8 characters.');
    }
    if (value.length > 128) {
      return const AppFailure(kind: FailureKind.validation, message: 'That password is too long.');
    }
    return null;
  }
}
