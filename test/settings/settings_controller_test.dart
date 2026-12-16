import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novum_eye/features/device/domain/device_models.dart';
import 'package:novum_eye/features/settings/data/settings_repository.dart';
import 'package:novum_eye/features/settings/domain/user_settings.dart';
import 'package:novum_eye/features/settings/presentation/settings_controller.dart';

void main() {
  test('starts from the stored settings', () async {
    final container = ProviderContainer(
      overrides: [
        settingsRepositoryProvider.overrideWithValue(
          InMemorySettingsRepository(const UserSettings(defaultZoom: ZoomLevel.x5)),
        ),
      ],
    );
    addTearDown(container.dispose);

    final settings = await container.read(settingsControllerProvider.future);
    expect(settings.defaultZoom, ZoomLevel.x5);
    expect(settings.shareDiagnostics, isFalse, reason: 'diagnostics stay off by default');
  });

  test('applies a change at once and writes it back', () async {
    final repository = InMemorySettingsRepository();
    final container = ProviderContainer(
      overrides: [settingsRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);

    await container.read(settingsControllerProvider.future);
    await container.read(settingsControllerProvider.notifier).change(
          (current) => current.copyWith(audioOutput: AudioOutput.glasses, shareDiagnostics: true),
        );

    expect(container.read(settingsControllerProvider).value?.audioOutput, AudioOutput.glasses);
    final stored = await repository.load();
    expect(stored.audioOutput, AudioOutput.glasses);
    expect(stored.shareDiagnostics, isTrue);
  });

  test('round-trips settings through JSON', () {
    const settings = UserSettings(
      defaultZoom: ZoomLevel.x10,
      audioOutput: AudioOutput.glasses,
      saveMediaAutomatically: false,
      shareDiagnostics: true,
      hapticFeedback: false,
    );
    final restored = UserSettings.fromJson(settings.toJson());
    expect(restored.defaultZoom, ZoomLevel.x10);
    expect(restored.audioOutput, AudioOutput.glasses);
    expect(restored.saveMediaAutomatically, isFalse);
    expect(restored.shareDiagnostics, isTrue);
    expect(restored.hapticFeedback, isFalse);
  });
}
