import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import '../../../core/errors/app_failure.dart';
import '../../../core/platform/clock.dart';
import '../../../core/utils/wav.dart';
import '../../device/domain/device_models.dart';
import '../domain/assistant_models.dart';
import '../domain/assistant_repository.dart';

/// A stand-in for the model pipeline during development.
///
/// It streams word by word with a realistic delay, produces real audio the
/// player can decode, and fails on request so the error path can be exercised
/// without breaking the backend. Selected only when the build says
/// `MOCK_BACKEND=true`.
class MockAssistantRepository implements AssistantRepository {
  MockAssistantRepository({
    Clock clock = const SystemClock(),
    Random? random,
    this.chunkDelay = const Duration(milliseconds: 70),
  })  : _clock = clock,
        _random = random ?? Random(11);

  final Clock _clock;
  final Random _random;
  final Duration chunkDelay;

  @override
  Future<String> transcribe(RecordedAudio audio) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (audio.bytes.isEmpty) {
      throw const AppFailure(
        kind: FailureKind.validation,
        message: 'Nothing was recorded. Hold the button while you speak.',
      );
    }
    return 'What am I looking at right now?';
  }

  @override
  Future<String> uploadImage(CapturedFrame frame) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    return 'sim-image-${frame.capturedAt.millisecondsSinceEpoch}';
  }

  @override
  Stream<AssistantEvent> respond({
    required String text,
    String? imageId,
    ZoomLevel? zoom,
  }) async* {
    final startedAt = _clock.now();
    final answer = _composeAnswer(hasImage: imageId != null, zoom: zoom);
    final buffer = StringBuffer();

    for (final word in answer.split(' ')) {
      await Future<void>.delayed(chunkDelay);
      buffer.write('$word ');
      yield ResponseDelta('$word ');
    }

    yield SpeechReady(audio: _synthesiseSpeech(), mimeType: 'audio/wav');

    yield AssistantCompleted(
      AssistantTurn(
        id: 'sim-turn-${startedAt.microsecondsSinceEpoch}',
        userText: text,
        responseText: buffer.toString().trim(),
        startedAt: startedAt,
        latency: _clock.now().difference(startedAt),
        zoom: zoom,
        usedImage: imageId != null,
      ),
    );
  }

  String _composeAnswer({required bool hasImage, ZoomLevel? zoom}) {
    final zoomPhrase = zoom == null ? '' : ' at ${zoom.label}';
    if (hasImage) {
      return 'This is the simulator picture$zoomPhrase. On real hardware the frame goes to the vision model, which describes what is in front of you and answers your question in one short sentence.';
    }
    return 'The simulator heard your question but has no frame attached. Capture a photo first, then ask again, and the answer will describe what the glasses see.';
  }

  /// A short, soft tone sequence so the playback path runs on real audio bytes.
  Uint8List _synthesiseSpeech() {
    const sampleRate = 16000;
    const totalSamples = sampleRate;
    final pcm = Uint8List(totalSamples * 2);
    final view = ByteData.sublistView(pcm);
    var phase = 0.0;
    for (var index = 0; index < totalSamples; index++) {
      final frequency = 180 + (_random.nextDouble() * 20);
      phase += 2 * pi * frequency / sampleRate;
      if (phase > 2 * pi) {
        phase -= 2 * pi;
      }
      final envelope = (1 - index / totalSamples).clamp(0.0, 1.0);
      final sample = (sin(phase) * 5000 * envelope).round().clamp(-32768, 32767);
      view.setInt16(index * 2, sample, Endian.little);
    }
    return WavEncoder.encodePcm16(pcm, sampleRate: sampleRate);
  }
}
