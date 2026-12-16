import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/platform/clock.dart';
import '../../../core/security/permission_service.dart';
import '../../../core/utils/wav.dart';
import '../../device/domain/device_models.dart';
import '../../device/domain/glasses_transport.dart';
import '../domain/assistant_models.dart';
import '../domain/assistant_repository.dart';

typedef DirectoryResolver = Future<Directory> Function();

/// Records from the phone microphone in the format the speech model wants:
/// 16 kHz mono WAV, which needs no server-side transcoding.
class PhoneAudioCaptureService implements AudioCaptureService {
  PhoneAudioCaptureService({
    AudioRecorder? recorder,
    Clock clock = const SystemClock(),
    DirectoryResolver? temporaryDirectory,
    PermissionService permissions = const DevicePermissionService(),
  })  : _recorder = recorder ?? AudioRecorder(),
        _clock = clock,
        _temporaryDirectory = temporaryDirectory ?? getTemporaryDirectory,
        _permissions = permissions;

  final AudioRecorder _recorder;
  final Clock _clock;
  final DirectoryResolver _temporaryDirectory;
  final PermissionService _permissions;

  bool _capturing = false;
  DateTime? _startedAt;
  String? _path;

  @override
  bool get isCapturing => _capturing;

  @override
  Future<void> start() async {
    if (_capturing) {
      return;
    }
    final permission = await _permissions.ensureMicrophone();
    if (permission != PermissionOutcome.granted) {
      throw const AppFailure(
        kind: FailureKind.permission,
        message: 'Novum Eye needs the microphone to hear you. Allow it and try again.',
      );
    }
    if (!await _recorder.hasPermission()) {
      throw const AppFailure(
        kind: FailureKind.permission,
        message: 'The microphone is not available to the app right now.',
      );
    }
    final directory = await _temporaryDirectory();
    final path = '${directory.path}/novum-${_clock.now().millisecondsSinceEpoch}.wav';
    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.wav,
        sampleRate: 16000,
        numChannels: 1,
        bitRate: 256000,
        autoGain: true,
        echoCancel: true,
        noiseSuppress: true,
      ),
      path: path,
    );
    _path = path;
    _startedAt = _clock.now();
    _capturing = true;
  }

  @override
  Future<RecordedAudio?> stop() async {
    if (!_capturing) {
      return null;
    }
    _capturing = false;
    final path = await _recorder.stop() ?? _path;
    final startedAt = _startedAt;
    _startedAt = null;
    _path = null;
    if (path == null) {
      return null;
    }
    final file = File(path);
    try {
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) {
        return null;
      }
      return RecordedAudio(
        bytes: bytes,
        fileName: 'speech.wav',
        mimeType: 'audio/wav',
        duration: startedAt == null ? Duration.zero : _clock.now().difference(startedAt),
      );
    } on FileSystemException catch (error) {
      throw AppFailure.fromException(error);
    } finally {
      if (file.existsSync()) {
        await file.delete();
      }
    }
  }

  @override
  Future<void> cancel() async {
    if (!_capturing) {
      return;
    }
    _capturing = false;
    _startedAt = null;
    _path = null;
    await _recorder.cancel();
  }

  @override
  Future<void> dispose() => _recorder.dispose();
}

/// Records through the glasses' own microphone.
///
/// The chunks arrive as PCM over the same transport that carries telemetry, and
/// are wrapped in a WAV container on the phone. Switching between this and the
/// phone microphone is a policy choice, not a rewrite.
class GlassesAudioCaptureService implements AudioCaptureService {
  GlassesAudioCaptureService({
    required GlassesTransport transport,
    Clock clock = const SystemClock(),
    this.maxSeconds = 60,
  })  : _transport = transport,
        _clock = clock;

  static const int sampleRate = 16000;
  static const int bytesPerSecond = sampleRate * 2;

  final GlassesTransport _transport;
  final Clock _clock;
  final int maxSeconds;

  final List<int> _buffer = <int>[];
  StreamSubscription<GlassesEvent>? _subscription;
  bool _capturing = false;
  DateTime? _startedAt;

  @override
  bool get isCapturing => _capturing;

  @override
  Future<void> start() async {
    if (_capturing) {
      return;
    }
    if (_transport.connectionState != GlassesConnectionState.connected) {
      throw const AppFailure(
        kind: FailureKind.hardware,
        message: 'Connect the glasses before talking through them.',
      );
    }
    _buffer.clear();
    await _transport.startAudioCapture();
    _subscription = _transport.events.listen((event) {
      if (event is AudioChunkReceived) {
        if (_buffer.length < maxSeconds * bytesPerSecond) {
          _buffer.addAll(event.pcm16);
        }
      }
    });
    _startedAt = _clock.now();
    _capturing = true;
  }

  @override
  Future<RecordedAudio?> stop() async {
    if (!_capturing) {
      return null;
    }
    _capturing = false;
    await _subscription?.cancel();
    _subscription = null;
    await _transport.stopAudioCapture();
    final startedAt = _startedAt;
    _startedAt = null;
    if (_buffer.isEmpty) {
      return null;
    }
    final wav = WavEncoder.encodePcm16(Uint8List.fromList(_buffer), sampleRate: sampleRate);
    _buffer.clear();
    return RecordedAudio(
      bytes: wav,
      fileName: 'speech.wav',
      mimeType: 'audio/wav',
      duration: startedAt == null ? Duration.zero : _clock.now().difference(startedAt),
    );
  }

  @override
  Future<void> cancel() async {
    if (!_capturing) {
      return;
    }
    _capturing = false;
    _startedAt = null;
    _buffer.clear();
    await _subscription?.cancel();
    _subscription = null;
    await _transport.stopAudioCapture();
  }

  @override
  Future<void> dispose() async {
    await cancel();
  }
}

/// Plays the spoken answer.
///
/// Bytes are written to a private temporary file, played, then deleted, so a
/// voice reply never accumulates on the device.
class JustAudioPlaybackService implements AudioPlaybackService {
  JustAudioPlaybackService({
    AudioPlayer? player,
    DirectoryResolver? temporaryDirectory,
    Clock clock = const SystemClock(),
  })  : _player = player ?? AudioPlayer(),
        _temporaryDirectory = temporaryDirectory ?? getTemporaryDirectory,
        _clock = clock;

  final AudioPlayer _player;
  final DirectoryResolver _temporaryDirectory;
  final Clock _clock;
  File? _current;

  @override
  Stream<bool> get playing => _player.playerStateStream.map((state) => state.playing).distinct();

  @override
  Future<void> play(Uint8List bytes, {String mimeType = 'audio/wav'}) async {
    if (bytes.isEmpty) {
      throw const AppFailure(
        kind: FailureKind.server,
        message: 'The spoken answer was empty.',
        code: 'empty_audio',
      );
    }
    await stop();
    final directory = await _temporaryDirectory();
    final extension = mimeType.contains('mpeg') ? 'mp3' : 'wav';
    final file = File('${directory.path}/reply-${_clock.now().microsecondsSinceEpoch}.$extension');
    await file.writeAsBytes(bytes, flush: true);
    _current = file;
    try {
      await _player.setFilePath(file.path);
      await _player.play();
    } on Object catch (error) {
      throw AppFailure.fromException(error).withMessage('The voice answer could not be played.');
    }
  }

  @override
  Future<void> stop() async {
    await _player.stop();
    final file = _current;
    _current = null;
    if (file != null && file.existsSync()) {
      await file.delete();
    }
  }

  @override
  Future<void> dispose() async {
    await stop();
    await _player.dispose();
  }
}
