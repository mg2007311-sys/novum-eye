import 'package:flutter/foundation.dart';

import '../../../core/errors/app_failure.dart';
import '../../device/domain/device_models.dart';

/// A finished exchange: what the person said, what the glasses saw, and what the
/// assistant answered.
@immutable
class AssistantTurn {
  const AssistantTurn({
    required this.id,
    required this.userText,
    required this.responseText,
    required this.startedAt,
    required this.latency,
    this.zoom,
    this.usedImage = false,
    this.audioSeconds = 0,
  });

  final String id;
  final String userText;
  final String responseText;
  final DateTime startedAt;
  final Duration latency;
  final ZoomLevel? zoom;
  final bool usedImage;
  final double audioSeconds;

  AssistantTurn copyWith({String? responseText, Duration? latency}) => AssistantTurn(
        id: id,
        userText: userText,
        responseText: responseText ?? this.responseText,
        startedAt: startedAt,
        latency: latency ?? this.latency,
        zoom: zoom,
        usedImage: usedImage,
        audioSeconds: audioSeconds,
      );
}

/// Where the voice comes from.
enum AudioSource { phone, glasses }

/// One piece of audio captured from a microphone, ready to upload.
@immutable
class RecordedAudio {
  const RecordedAudio({
    required this.bytes,
    required this.fileName,
    required this.mimeType,
    required this.duration,
  });

  final Uint8List bytes;
  final String fileName;
  final String mimeType;
  final Duration duration;

  double get seconds => duration.inMilliseconds / 1000;
}

/// What the assistant pipeline reports while it works.
@immutable
sealed class AssistantEvent {
  const AssistantEvent();
}

class TranscriptionReady extends AssistantEvent {
  const TranscriptionReady(this.text);

  final String text;
}

class ResponseDelta extends AssistantEvent {
  const ResponseDelta(this.text);

  final String text;
}

class SpeechReady extends AssistantEvent {
  const SpeechReady({required this.audio, required this.mimeType});

  final Uint8List audio;
  final String mimeType;
}

class AssistantCompleted extends AssistantEvent {
  const AssistantCompleted(this.turn);

  final AssistantTurn turn;
}

class AssistantFailed extends AssistantEvent {
  const AssistantFailed(this.failure);

  final AppFailure failure;
}
