import 'dart:convert';

import '../../../core/errors/app_failure.dart';
import '../../../core/network/api_client.dart';
import '../../../core/platform/clock.dart';
import '../../device/domain/device_models.dart';
import '../domain/assistant_models.dart';
import '../domain/assistant_repository.dart';

/// The model-agnostic side of the product.
///
/// The app speaks one contract to the Novum backend; the backend decides whether
/// a turn is served by a serverless endpoint or a dedicated GPU, and which VLM,
/// STT or TTS model answers. Swapping models is a server change, never an app
/// release, and no model credential ever reaches the device.
class AssistantApi implements AssistantRepository {
  AssistantApi({required ApiClient client, Clock clock = const SystemClock()})
      : _client = client,
        _clock = clock;

  final ApiClient _client;
  final Clock _clock;

  @override
  Future<String> transcribe(RecordedAudio audio) async {
    final response = await _client.postMultipart(
      '/v1/stt',
      field: 'audio',
      bytes: audio.bytes,
      fileName: audio.fileName,
      fields: <String, String>{'language': 'auto', 'sample_rate': '16000'},
    );
    final text = response['text'];
    if (text is! String || text.trim().isEmpty) {
      throw const AppFailure(
        kind: FailureKind.validation,
        message: 'We could not hear that. Try again and speak a little closer to the glasses.',
      );
    }
    return text.trim();
  }

  @override
  Future<String> uploadImage(CapturedFrame frame) async {
    final response = await _client.postMultipart(
      '/v1/images',
      field: 'image',
      bytes: frame.bytes,
      fileName: 'frame.${frame.mimeType.split('/').last}',
    );
    final id = response['id'];
    if (id is! String || id.isEmpty) {
      throw const AppFailure(
        kind: FailureKind.server,
        message: 'The photo could not be sent. Try again.',
        code: 'image_id_missing',
      );
    }
    return id;
  }

  @override
  Stream<AssistantEvent> respond({
    required String text,
    String? imageId,
    ZoomLevel? zoom,
  }) async* {
    final startedAt = _clock.now();
    final buffer = StringBuffer();
    var completed = false;

    final events = _client.postSse(
      '/v1/assistant/respond',
      body: <String, dynamic>{
        'text': text,
        'image_id': ?imageId,
        if (zoom != null) 'zoom': zoom.factor,
        'response_style': 'concise_voice',
        'stream_audio': true,
      },
    );

    try {
      await for (final event in events) {
        final payload = event.dataAsJson();
        switch (event.event) {
          case 'delta':
            final delta = payload?['text'];
            if (delta is String && delta.isNotEmpty) {
              buffer.write(delta);
              yield ResponseDelta(delta);
            }
          case 'audio':
            final encoded = payload?['audio_base64'];
            if (encoded is String && encoded.isNotEmpty) {
              yield SpeechReady(
                audio: base64Decode(encoded),
                mimeType: payload?['mime'] as String? ?? 'audio/wav',
              );
            }
          case 'done':
            completed = true;
            yield AssistantCompleted(
              AssistantTurn(
                id: payload?['turn_id'] as String? ?? 'turn-${startedAt.microsecondsSinceEpoch}',
                userText: text,
                responseText: buffer.toString(),
                startedAt: startedAt,
                latency: _clock.now().difference(startedAt),
                zoom: zoom,
                usedImage: imageId != null,
              ),
            );
          case 'error':
            throw AppFailure(
              kind: FailureKind.server,
              message: payload?['message'] as String? ?? 'The assistant could not answer. Try again.',
              code: payload?['code'] as String?,
            );
          default:
            break;
        }
      }
      if (!completed) {
        throw const AppFailure(
          kind: FailureKind.server,
          message: 'The answer stopped before it finished. Try again.',
          code: 'stream_incomplete',
        );
      }
    } on AppFailure catch (failure) {
      yield AssistantFailed(failure);
    }
  }
}
