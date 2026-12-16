import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../data/settings_repository.dart';
import '../domain/user_settings.dart';

final settingsRepositoryProvider =
    Provider<SettingsRepository>((ref) => PreferencesSettingsRepository(logger: ref.watch(appLoggerProvider)));

/// The person's choices, loaded once and written back as they change.
class SettingsController extends AsyncNotifier<UserSettings> {
  @override
  Future<UserSettings> build() => ref.watch(settingsRepositoryProvider).load();

  /// Applies a change, shows it at once, then writes it.
  Future<void> change(UserSettings Function(UserSettings current) transform) async {
    final current = state.value ?? const UserSettings();
    final updated = transform(current);
    state = AsyncValue<UserSettings>.data(updated);
    try {
      await ref.read(settingsRepositoryProvider).save(updated);
    } on Object catch (error) {
      state = AsyncValue<UserSettings>.error(error, StackTrace.current);
    }
  }
}

final settingsControllerProvider =
    AsyncNotifierProvider<SettingsController, UserSettings>(SettingsController.new);
