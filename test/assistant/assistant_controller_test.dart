import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novum_eye/core/errors/app_failure.dart';
import 'package:novum_eye/core/providers.dart';
import 'package:novum_eye/core/security/permission_service.dart';
import 'package:novum_eye/features/assistant/presentation/assistant_controller.dart';
import 'package:novum_eye/features/device/data/mock_glasses_transport.dart';
import 'package:novum_eye/features/device/presentation/device_controller.dart';

import '../support/fakes.dart';

ProviderContainer buildContainer({
  required FakeAudioCapture capture,
  required FakePlayback playback,
  required FakeAssistantRepository repository,
}) {
  final container = ProviderContainer(
    overrides: [
      appConfigProvider.overrideWithValue(testConfig()),
      permissionServiceProvider.overrideWithValue(const GrantingPermissionService()),
      glassesTransportProvider.overrideWith(
        (ref) => MockGlassesTransport(
          bundle: FakeAssetBundle(),
          clock: fixedClock(),
          latency: Duration.zero,
        ),
      ),
      phoneAudioCaptureProvider.overrideWithValue(capture),
      glassesAudioCaptureProvider.overrideWithValue(capture),
      audioPlaybackProvider.overrideWithValue(playback),
      assistantRepositoryProvider.overrideWithValue(repository),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test('runs a whole turn: record, transcribe, stream, speak', () async {
    final capture = FakeAudioCapture(audio: sampleRecording());
    final playback = FakePlayback();
    final repository = FakeAssistantRepository();
    final container = buildContainer(capture: capture, playback: playback, repository: repository);
    final controller = container.read(assistantControllerProvider.notifier);

    await controller.startListening();
    expect(container.read(assistantControllerProvider).stage, AssistantStage.listening);
    expect(capture.started, isTrue);

    await controller.stopAndAsk();
    await pumpEventQueue();

    final state = container.read(assistantControllerProvider);
    expect(state.stage, AssistantStage.answered);
    expect(state.transcript, 'What is in front of me?');
    expect(state.answer, 'A wooden desk and a lamp.');
    expect(state.lastTurn?.latency, const Duration(milliseconds: 420));
    expect(state.hasReplay, isTrue);
    expect(playback.played, hasLength(1));
  });

  test('reports a transcription failure and stops there', () async {
    final capture = FakeAudioCapture(audio: sampleRecording());
    final playback = FakePlayback();
    final repository = FakeAssistantRepository(failTranscription: true);
    final container = buildContainer(capture: capture, playback: playback, repository: repository);
    final controller = container.read(assistantControllerProvider.notifier);

    await controller.startListening();
    await controller.stopAndAsk();
    await pumpEventQueue();

    final state = container.read(assistantControllerProvider);
    expect(state.stage, AssistantStage.failed);
    expect(state.failure?.kind, FailureKind.validation);
    expect(playback.played, isEmpty);
  });

  test('asks the person to try again when nothing was recorded', () async {
    final capture = FakeAudioCapture(audio: null);
    final container = buildContainer(
      capture: capture,
      playback: FakePlayback(),
      repository: FakeAssistantRepository(),
    );
    final controller = container.read(assistantControllerProvider.notifier);

    await controller.startListening();
    await controller.stopAndAsk();

    final state = container.read(assistantControllerProvider);
    expect(state.stage, AssistantStage.idle);
    expect(state.failure?.kind, FailureKind.validation);
  });

  test('attaches the last frame when one exists', () async {
    final repository = FakeAssistantRepository();
    final container = buildContainer(
      capture: FakeAudioCapture(audio: sampleRecording()),
      playback: FakePlayback(),
      repository: repository,
    );

    final device = container.read(deviceControllerProvider.notifier);
    await device.scan();
    await device.connect(container.read(deviceControllerProvider).devices.first);
    await device.captureFrame();

    final controller = container.read(assistantControllerProvider.notifier);
    await controller.startListening();
    await controller.stopAndAsk();
    await pumpEventQueue();

    expect(repository.uploadedImages, 1);
    expect(container.read(assistantControllerProvider).lastTurn?.usedImage, isTrue);
  });

  test('does not send a photo when the person turns the switch off', () async {
    final repository = FakeAssistantRepository();
    final container = buildContainer(
      capture: FakeAudioCapture(audio: sampleRecording()),
      playback: FakePlayback(),
      repository: repository,
    );
    final controller = container.read(assistantControllerProvider.notifier);
    controller.setAttachFrame(value: false);

    await controller.startListening();
    await controller.stopAndAsk();
    await pumpEventQueue();

    expect(repository.uploadedImages, 0);
  });

  test('reports a refused microphone permission', () async {
    final capture = FakeAudioCapture(
      audio: sampleRecording(),
      startFailure: const AppFailure(
        kind: FailureKind.permission,
        message: 'Novum Eye needs the microphone to hear you.',
      ),
    );
    final container = buildContainer(
      capture: capture,
      playback: FakePlayback(),
      repository: FakeAssistantRepository(),
    );
    final controller = container.read(assistantControllerProvider.notifier);

    await controller.startListening();
    final state = container.read(assistantControllerProvider);
    expect(state.stage, AssistantStage.failed);
    expect(state.failure?.kind, FailureKind.permission);
  });

  test('cancel resets the turn and stops the capture', () async {
    final capture = FakeAudioCapture(audio: sampleRecording());
    final container = buildContainer(
      capture: capture,
      playback: FakePlayback(),
      repository: FakeAssistantRepository(),
    );
    final controller = container.read(assistantControllerProvider.notifier);

    await controller.startListening();
    await controller.cancel();

    expect(capture.cancelled, isTrue);
    expect(container.read(assistantControllerProvider).stage, AssistantStage.idle);
  });
}
