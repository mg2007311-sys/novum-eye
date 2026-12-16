import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/providers.dart';
import '../../device/presentation/device_controller.dart';
import '../data/assistant_api.dart';
import '../data/audio_services.dart';
import '../data/mock_assistant_repository.dart';
import '../domain/assistant_models.dart';
import '../domain/assistant_repository.dart';

/// The model pipeline. Mock or real is chosen once, from the build config.
final assistantRepositoryProvider = Provider<AssistantRepository>((ref) {
  final config = ref.watch(appConfigProvider);
  if (config.useMockBackend) {
    return MockAssistantRepository(clock: ref.watch(clockProvider));
  }
  return AssistantApi(client: ref.watch(apiClientProvider), clock: ref.watch(clockProvider));
});

final phoneAudioCaptureProvider = Provider<AudioCaptureService>((ref) {
  final service = PhoneAudioCaptureService(
    clock: ref.watch(clockProvider),
    permissions: ref.watch(permissionServiceProvider),
  );
  ref.onDispose(() => unawaited(service.dispose()));
  return service;
});

final glassesAudioCaptureProvider = Provider<AudioCaptureService>((ref) {
  final service = GlassesAudioCaptureService(
    transport: ref.watch(glassesTransportProvider),
    clock: ref.watch(clockProvider),
  );
  ref.onDispose(() => unawaited(service.dispose()));
  return service;
});

final audioPlaybackProvider = Provider<AudioPlaybackService>((ref) {
  final service = JustAudioPlaybackService(clock: ref.watch(clockProvider));
  ref.onDispose(() => unawaited(service.dispose()));
  return service;
});

enum AssistantStage { idle, listening, transcribing, thinking, speaking, answered, failed }

@immutable
class AssistantState {
  const AssistantState({
    this.stage = AssistantStage.idle,
    this.transcript = '',
    this.answer = '',
    this.failure,
    this.lastTurn,
    this.attachFrame = true,
    this.source = AudioSource.phone,
    this.recordedSeconds = 0,
    this.hasReplay = false,
  });

  final AssistantStage stage;
  final String transcript;
  final String answer;
  final AppFailure? failure;
  final AssistantTurn? lastTurn;
  final bool attachFrame;
  final AudioSource source;
  final double recordedSeconds;
  final bool hasReplay;

  bool get isRecording => stage == AssistantStage.listening;

  bool get isWorking =>
      stage == AssistantStage.transcribing ||
      stage == AssistantStage.thinking ||
      stage == AssistantStage.speaking;

  String get stageLabel => switch (stage) {
        AssistantStage.idle => 'Ready',
        AssistantStage.listening => 'Listening',
        AssistantStage.transcribing => 'Transcribing',
        AssistantStage.thinking => 'Thinking',
        AssistantStage.speaking => 'Speaking',
        AssistantStage.answered => 'Answered',
        AssistantStage.failed => 'Something went wrong',
      };

  AssistantState copyWith({
    AssistantStage? stage,
    String? transcript,
    String? answer,
    AppFailure? failure,
    bool clearFailure = false,
    AssistantTurn? lastTurn,
    bool? attachFrame,
    AudioSource? source,
    double? recordedSeconds,
    bool? hasReplay,
  }) {
    return AssistantState(
      stage: stage ?? this.stage,
      transcript: transcript ?? this.transcript,
      answer: answer ?? this.answer,
      failure: clearFailure ? null : (failure ?? this.failure),
      lastTurn: lastTurn ?? this.lastTurn,
      attachFrame: attachFrame ?? this.attachFrame,
      source: source ?? this.source,
      recordedSeconds: recordedSeconds ?? this.recordedSeconds,
      hasReplay: hasReplay ?? this.hasReplay,
    );
  }
}

/// Drives one question end to end: record, transcribe, attach a frame, stream
/// the answer, speak it. Every step has its own failure state, so a person can
/// see where a turn stopped instead of a spinner that never ends.
class AssistantController extends Notifier<AssistantState> {
  StreamSubscription<AssistantEvent>? _respondSubscription;
  Timer? _elapsedTimer;
  Uint8List? _lastSpeech;
  String _lastSpeechMime = 'audio/wav';
  bool _cancelled = false;

  @override
  AssistantState build() {
    ref.onDispose(() {
      unawaited(_respondSubscription?.cancel());
      _elapsedTimer?.cancel();
    });
    return const AssistantState();
  }

  AudioCaptureService _captureFor(AudioSource source) {
    return source == AudioSource.glasses
        ? ref.read(glassesAudioCaptureProvider)
        : ref.read(phoneAudioCaptureProvider);
  }

  void setSource(AudioSource source) {
    if (state.isRecording) {
      return;
    }
    state = state.copyWith(source: source, clearFailure: true);
  }

  void setAttachFrame({required bool value}) {
    state = state.copyWith(attachFrame: value);
  }

  Future<void> startListening() async {
    if (state.isRecording || state.isWorking) {
      return;
    }
    _cancelled = false;
    state = state.copyWith(
      stage: AssistantStage.listening,
      clearFailure: true,
      transcript: '',
      answer: '',
      recordedSeconds: 0,
    );
    try {
      await _captureFor(state.source).start();
      _startElapsedTimer();
    } on AppFailure catch (failure) {
      _stopElapsedTimer();
      state = state.copyWith(stage: AssistantStage.failed, failure: failure);
    } on Object catch (error) {
      _stopElapsedTimer();
      state = state.copyWith(stage: AssistantStage.failed, failure: AppFailure.fromException(error));
    }
  }

  Future<void> stopAndAsk() async {
    if (!state.isRecording) {
      return;
    }
    _stopElapsedTimer();
    RecordedAudio? audio;
    try {
      audio = await _captureFor(state.source).stop();
    } on AppFailure catch (failure) {
      state = state.copyWith(stage: AssistantStage.failed, failure: failure);
      return;
    }
    if (audio == null) {
      state = state.copyWith(
        stage: AssistantStage.idle,
        failure: const AppFailure(
          kind: FailureKind.validation,
          message: 'Nothing was recorded. Hold the button while you speak, then release.',
        ),
      );
      return;
    }
    await _runPipeline(audio);
  }

  Future<void> cancel() async {
    _cancelled = true;
    _stopElapsedTimer();
    await _respondSubscription?.cancel();
    _respondSubscription = null;
    await _captureFor(state.source).cancel();
    await ref.read(audioPlaybackProvider).stop();
    state = const AssistantState();
  }

  Future<void> replay() async {
    final speech = _lastSpeech;
    if (speech == null) {
      return;
    }
    await _play(speech, _lastSpeechMime);
  }

  void dismissFailure() {
    state = state.copyWith(clearFailure: true, stage: state.stage == AssistantStage.failed ? AssistantStage.idle : state.stage);
  }

  Future<void> _runPipeline(RecordedAudio audio) async {
    final repository = ref.read(assistantRepositoryProvider);
    state = state.copyWith(stage: AssistantStage.transcribing, clearFailure: true);

    String text;
    try {
      text = await repository.transcribe(audio);
    } on AppFailure catch (failure) {
      state = state.copyWith(stage: AssistantStage.failed, failure: failure);
      return;
    } on Object catch (error) {
      state = state.copyWith(stage: AssistantStage.failed, failure: AppFailure.fromException(error));
      return;
    }
    if (_cancelled) {
      return;
    }
    state = state.copyWith(stage: AssistantStage.thinking, transcript: text);

    String? imageId;
    if (state.attachFrame) {
      final frame = ref.read(deviceControllerProvider).lastFrame;
      if (frame != null) {
        try {
          imageId = await repository.uploadImage(frame);
        } on AppFailure catch (failure) {
          state = state.copyWith(stage: AssistantStage.failed, failure: failure);
          return;
        }
      }
    }

    final buffer = StringBuffer();
    final finished = Completer<void>();
    final zoom = ref.read(deviceControllerProvider).status?.zoom;

    await _respondSubscription?.cancel();
    _respondSubscription = repository
        .respond(text: text, imageId: imageId, zoom: zoom)
        .listen(
      (event) {
        switch (event) {
          case TranscriptionReady(:final text):
            state = state.copyWith(transcript: text);
          case ResponseDelta(:final text):
            buffer.write(text);
            state = state.copyWith(answer: buffer.toString());
          case SpeechReady(:final audio, :final mimeType):
            _lastSpeech = audio;
            _lastSpeechMime = mimeType;
            state = state.copyWith(hasReplay: true);
            unawaited(_play(audio, mimeType));
          case AssistantCompleted(:final turn):
            state = state.copyWith(
              stage: AssistantStage.answered,
              answer: turn.responseText.isEmpty ? buffer.toString() : turn.responseText,
              lastTurn: turn,
            );
          case AssistantFailed(:final failure):
            state = state.copyWith(stage: AssistantStage.failed, failure: failure);
        }
      },
      onError: (Object error) {
        state = state.copyWith(
          stage: AssistantStage.failed,
          failure: AppFailure.fromException(error),
        );
      },
      onDone: () {
        if (!finished.isCompleted) {
          finished.complete();
        }
      },
      cancelOnError: true,
    );
    await finished.future;
  }

  Future<void> _play(Uint8List bytes, String mimeType) async {
    if (_cancelled) {
      return;
    }
    state = state.copyWith(stage: AssistantStage.speaking);
    try {
      await ref.read(audioPlaybackProvider).play(bytes, mimeType: mimeType);
      if (!_cancelled && state.stage == AssistantStage.speaking) {
        state = state.copyWith(stage: AssistantStage.answered);
      }
    } on AppFailure catch (failure) {
      state = state.copyWith(failure: failure);
    }
  }

  void _startElapsedTimer() {
    _elapsedTimer?.cancel();
    _elapsedTimer = Timer.periodic(const Duration(milliseconds: 200), (timer) {
      if (!state.isRecording) {
        timer.cancel();
        return;
      }
      state = state.copyWith(recordedSeconds: state.recordedSeconds + 0.2);
    });
  }

  void _stopElapsedTimer() {
    _elapsedTimer?.cancel();
    _elapsedTimer = null;
  }
}

final assistantControllerProvider =
    NotifierProvider<AssistantController, AssistantState>(AssistantController.new);
