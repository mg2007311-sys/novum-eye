import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novum_eye/core/providers.dart';
import 'package:novum_eye/core/security/permission_service.dart';
import 'package:novum_eye/features/assistant/presentation/assistant_controller.dart';
import 'package:novum_eye/features/device/data/mock_glasses_transport.dart';
import 'package:novum_eye/features/device/domain/device_models.dart';
import 'package:novum_eye/features/device/presentation/device_controller.dart';
import 'package:novum_eye/features/gallery/data/media_store.dart';
import 'package:novum_eye/features/gallery/domain/media_models.dart';
import 'package:novum_eye/features/gallery/presentation/gallery_controller.dart';

import '../support/fakes.dart';

/// The flow a person actually performs, run end to end against the simulator:
/// connect, frame a shot, ask a question, and find the photo in the gallery.
void main() {
  test('a simulated session works from pairing to answer', () async {
    final mediaRoot = Directory.systemTemp.createTempSync('novum-flow');
    addTearDown(() {
      if (mediaRoot.existsSync()) {
        mediaRoot.deleteSync(recursive: true);
      }
    });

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
        mediaRepositoryProvider.overrideWithValue(
          FileMediaStore(rootDirectory: () async => mediaRoot),
        ),
        phoneAudioCaptureProvider.overrideWithValue(FakeAudioCapture(audio: sampleRecording())),
        audioPlaybackProvider.overrideWithValue(FakePlayback()),
        assistantRepositoryProvider.overrideWithValue(FakeAssistantRepository()),
      ],
    );
    addTearDown(container.dispose);

    // Opening the gallery starts the media intake.
    expect(await container.read(galleryControllerProvider.future), isEmpty);

    final device = container.read(deviceControllerProvider.notifier);
    await device.scan();
    await device.connect(container.read(deviceControllerProvider).devices.first);
    expect(container.read(deviceControllerProvider).isConnected, isTrue);

    await device.setZoom(ZoomLevel.x5);
    expect(container.read(deviceControllerProvider).status?.zoom, ZoomLevel.x5);

    await device.captureFrame();
    await device.fetchLatestMedia();

    // The intake saves to disk asynchronously; give the file system a moment.
    List<MediaItem> items = const <MediaItem>[];
    for (var attempt = 0; attempt < 40; attempt++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      items = await container.read(galleryControllerProvider.future);
      if (items.isNotEmpty) {
        break;
      }
    }
    expect(items, hasLength(1));
    expect(File(items.single.localPath).existsSync(), isTrue);

    final assistant = container.read(assistantControllerProvider.notifier);
    await assistant.startListening();
    await assistant.stopAndAsk();

    final turn = container.read(assistantControllerProvider);
    expect(turn.stage, AssistantStage.answered);
    expect(turn.answer, isNotEmpty);
    expect(turn.lastTurn?.usedImage, isTrue);
  });
}
