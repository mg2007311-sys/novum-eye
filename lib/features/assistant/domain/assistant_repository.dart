import 'dart:typed_data';

import '../../device/domain/device_models.dart';
import 'assistant_models.dart';

/// The AI pipeline, from the app's point of view.
///
/// The app never holds a model key and never picks a model. It sends audio and
/// an optional frame to the Novum backend and gets text and speech back, which
/// is what lets the models change without shipping a new app.
abstract class AssistantRepository {
  /// Turns recorded speech into text.
  Future<String> transcribe(RecordedAudio audio);

  /// Uploads one frame and returns the reference the assistant call needs.
  Future<String> uploadImage(CapturedFrame frame);

  /// Streams the answer: text as it is produced, then the spoken version.
  Stream<AssistantEvent> respond({
    required String text,
    String? imageId,
    ZoomLevel? zoom,
  });
}

/// Records from the device or from the glasses, behind one interface.
abstract class AudioCaptureService {
  bool get isCapturing;

  Future<void> start();

  /// Stops and returns what was captured, or null when nothing was recorded.
  Future<RecordedAudio?> stop();

  Future<void> cancel();

  Future<void> dispose();
}

/// Plays the spoken answer back through the phone or the glasses.
abstract class AudioPlaybackService {
  Future<void> play(Uint8List bytes, {String mimeType = 'audio/wav'});

  Future<void> stop();

  Stream<bool> get playing;

  Future<void> dispose();
}
