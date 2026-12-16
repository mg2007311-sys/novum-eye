import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../data/auth_api.dart';
import '../data/auth_repository_impl.dart';
import '../data/mock_auth_repository.dart';
import '../domain/auth_repository.dart';
import '../domain/auth_session.dart';

final authApiProvider = Provider<AuthApi>((ref) => AuthApi(client: ref.watch(apiClientProvider)));

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final config = ref.watch(appConfigProvider);
  if (config.useMockBackend) {
    return MockAuthRepository(clock: ref.watch(clockProvider));
  }
  return AuthRepositoryImpl(
    api: ref.watch(authApiProvider),
    tokenManager: ref.watch(tokenManagerProvider),
    logger: ref.watch(appLoggerProvider),
  );
});

/// The signed-in person, or null when nobody is signed in.
///
/// The whole app watches this: a null value shows the sign-in screen, a value
/// shows the shell. Failures stay in the state so the form can explain what went
/// wrong without a second request.
class AuthController extends AsyncNotifier<AuthUser?> {
  @override
  Future<AuthUser?> build() => ref.watch(authRepositoryProvider).restore();

  Future<bool> signIn({required String email, required String password}) async {
    state = const AsyncValue<AuthUser?>.loading();
    final result = await AsyncValue.guard(
      () => ref.read(authRepositoryProvider).signIn(email: email, password: password),
    );
    state = result;
    return result.hasValue;
  }

  Future<void> signOut() async {
    await ref.read(authRepositoryProvider).signOut();
    state = const AsyncValue<AuthUser?>.data(null);
  }

  Future<bool> deleteAccount() async {
    state = const AsyncValue<AuthUser?>.loading();
    final result = await AsyncValue.guard(() async {
      await ref.read(authRepositoryProvider).deleteAccount();
      return null;
    });
    state = result;
    return result.hasValue;
  }

  void clearError() {
    final current = state;
    if (current.hasError) {
      state = AsyncValue<AuthUser?>.data(current.value);
    }
  }
}

final authControllerProvider = AsyncNotifierProvider<AuthController, AuthUser?>(AuthController.new);
