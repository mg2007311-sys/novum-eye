import 'dart:async';

import 'package:flutter/services.dart';
import 'package:novum_eye/core/config/app_config.dart';
import 'package:novum_eye/core/errors/app_failure.dart';
import 'package:novum_eye/core/platform/clock.dart';
import 'package:novum_eye/core/security/permission_service.dart';
import 'package:novum_eye/features/assistant/domain/assistant_models.dart';
import 'package:novum_eye/features/assistant/domain/assistant_repository.dart';
import 'package:novum_eye/features/device/domain/device_models.dart';

/// A config that points at a test host and keeps the simulator on.
AppConfig testConfig({
  AppEnvironment environment = AppEnvironment.development,
  String apiBaseUrl = 'https://api.test.novum.example',
  bool useMockGlasses = true,
  bool useMockBackend = true,
}) {
  return AppConfig(
    environment: environment,
    apiBaseUrl: apiBaseUrl,
    requestTimeout: const Duration(seconds: 2),
    streamIdleTimeout: const Duration(seconds: 2),
    maxAttempts: 3,
    useMockGlasses: useMockGlasses,
    useMockBackend: useMockBackend,
    appName: 'Novum Eye',
  );
}

/// Serves the bundled simulator assets without a running app.
class FakeAssetBundle extends CachingAssetBundle {
  FakeAssetBundle({this.bytes});

  final Uint8List? bytes;

  @override
  Future<ByteData> load(String key) async {
    final data = bytes ?? Uint8List.fromList(List<int>.generate(64, (index) => index));
    return ByteData.sublistView(data);
  }
}

/// Refuses every permission request, for the denied path.
class DenyingPermissionService implements PermissionService {
  const DenyingPermissionService();

  @override
  Future<PermissionOutcome> ensureBluetooth() async => PermissionOutcome.denied;

  @override
  Future<PermissionOutcome> ensureMicrophone() async => PermissionOutcome.permanentlyDenied;

  @override
  Future<PermissionOutcome> ensureCamera() async => PermissionOutcome.denied;

  @override
  Future<bool> openSettings() async => false;
}

/// Records what the assistant controller asked for.
class FakeAudioCapture implements AudioCaptureService {
  FakeAudioCapture({this.audio, this.startFailure, this.captureDelay = Duration.zero});

  final RecordedAudio? audio;
  final AppFailure? startFailure;
  final Duration captureDelay;

  bool started = false;
  bool stopped = false;
  bool cancelled = false;

  @override
  bool get isCapturing => started && !stopped && !cancelled;

  @override
  Future<void> start() async {
    if (startFailure != null) {
      throw startFailure!;
    }
    started = true;
  }

  @override
  Future<RecordedAudio?> stop() async {
    stopped = true;
    if (captureDelay > Duration.zero) {
      await Future<void>.delayed(captureDelay);
    }
    return audio;
  }

  @override
  Future<void> cancel() async {
    cancelled = true;
  }

  @override
  Future<void> dispose() async {}
}

class FakePlayback implements AudioPlaybackService {
  final List<Uint8List> played = <Uint8List>[];
  int stopCount = 0;

  @override
  Stream<bool> get playing => const Stream<bool>.empty();

  @override
  Future<void> play(Uint8List bytes, {String mimeType = 'audio/wav'}) async {
    played.add(bytes);
  }

  @override
  Future<void> stop() async {
    stopCount++;
  }

  @override
  Future<void> dispose() async {}
}

/// A repository whose streaming behaviour a test controls exactly.
class FakeAssistantRepository implements AssistantRepository {
  FakeAssistantRepository({
    this.transcript = 'What is in front of me?',
    this.answerWords = const <String>['A', 'wooden', 'desk', 'and', 'a', 'lamp.'],
    this.failTranscription = false,
    this.failUpload = false,
    this.speech = const <int>[1, 2, 3, 4],
    this.uploadedImages = 0,
  });

  final String transcript;
  final List<String> answerWords;
  final bool failTranscription;
  final bool failUpload;
  final List<int> speech;
  int uploadedImages;

  @override
  Future<String> transcribe(RecordedAudio audio) async {
    if (failTranscription) {
      throw const AppFailure(kind: FailureKind.validation, message: 'We could not hear that.');
    }
    return transcript;
  }

  @override
  Future<String> uploadImage(CapturedFrame frame) async {
    if (failUpload) {
      throw const AppFailure(kind: FailureKind.server, message: 'The photo could not be sent.');
    }
    uploadedImages++;
    return 'image-1';
  }

  @override
  Stream<AssistantEvent> respond({required String text, String? imageId, ZoomLevel? zoom}) async* {
    final startedAt = DateTime.utc(2026, 1, 1);
    final buffer = StringBuffer();
    for (final word in answerWords) {
      buffer.write('$word ');
      yield ResponseDelta('$word ');
    }
    yield SpeechReady(audio: Uint8List.fromList(speech), mimeType: 'audio/wav');
    yield AssistantCompleted(
      AssistantTurn(
        id: 'turn-1',
        userText: text,
        responseText: buffer.toString().trim(),
        startedAt: startedAt,
        latency: const Duration(milliseconds: 420),
        zoom: zoom,
        usedImage: imageId != null,
      ),
    );
  }
}

RecordedAudio sampleRecording() => RecordedAudio(
      bytes: Uint8List.fromList(List<int>.generate(3200, (index) => index % 256)),
      fileName: 'speech.wav',
      mimeType: 'audio/wav',
      duration: const Duration(seconds: 2),
    );

FixedClock fixedClock() => FixedClock(DateTime.utc(2026, 1, 1, 12));
