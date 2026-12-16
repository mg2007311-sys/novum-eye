import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/services.dart';

import '../../../core/platform/clock.dart';
import '../domain/device_models.dart';
import '../domain/glasses_transport.dart';

/// A pair of glasses that exists only in software.
///
/// It behaves like the hardware: it advertises, connects, reports battery,
/// changes zoom, captures frames from a bundled image, streams 16 kHz PCM and
/// hands over a recorded clip. Every flow in the app can therefore be built and
/// tested end to end before the first physical pair exists, and the real
/// adapter can be dropped in without touching the screens or the AI pipeline.
class MockGlassesTransport implements GlassesTransport {
  MockGlassesTransport({
    AssetBundle? bundle,
    Clock clock = const SystemClock(),
    Random? random,
    this.latency = const Duration(milliseconds: 200),
    this.batteryInterval = const Duration(seconds: 30),
    this.simulatedBattery = 82,
  })  : _bundle = bundle ?? rootBundle,
        _clock = clock,
        _random = random ?? Random(7);

  static const String simulatorId = 'simulator';
  static const String frameAsset = 'assets/media/simulator_frame.png';
  static const String clipAsset = 'assets/media/simulator_clip.mp4';
  static const int sampleRate = 16000;

  final AssetBundle _bundle;
  final Clock _clock;
  final Random _random;
  final Duration latency;
  final Duration batteryInterval;
  final int simulatedBattery;

  final StreamController<GlassesConnectionState> _connectionController =
      StreamController<GlassesConnectionState>.broadcast();
  final StreamController<GlassesEvent> _eventController = StreamController<GlassesEvent>.broadcast();

  GlassesConnectionState _connectionState = GlassesConnectionState.idle;
  GlassesStatus? _status;
  Timer? _batteryTimer;
  Timer? _audioTimer;
  int _sequence = 0;
  int _battery = 0;
  bool _disposed = false;
  double _phase = 0;

  @override
  String get id => simulatorId;

  @override
  bool get isSimulated => true;

  @override
  GlassesConnectionState get connectionState => _connectionState;

  @override
  GlassesStatus? get status => _status;

  @override
  Stream<GlassesConnectionState> get connectionStates => _connectionController.stream;

  @override
  Stream<GlassesEvent> get events => _eventController.stream;

  @override
  Future<List<GlassesDevice>> scan({Duration timeout = const Duration(seconds: 6)}) async {
    _ensureUsable();
    _setConnectionState(GlassesConnectionState.scanning);
    await Future<void>.delayed(latency);
    _setConnectionState(_status == null ? GlassesConnectionState.idle : GlassesConnectionState.connected);
    return <GlassesDevice>[
      GlassesDevice(
        id: simulatorId,
        name: 'Novum Eye (simulator)',
        rssi: -42 - _random.nextInt(12),
        firmwareVersion: 'sim-1.4.0',
        isSimulated: true,
      ),
    ];
  }

  @override
  Future<void> connect(GlassesDevice device) async {
    _ensureUsable();
    if (device.id != simulatorId) {
      throw StateError('The simulator only connects to its own device entry.');
    }
    _setConnectionState(GlassesConnectionState.connecting);
    await Future<void>.delayed(latency);
    _battery = simulatedBattery;
    _status = GlassesStatus(
      batteryPercent: _battery,
      charging: false,
      zoom: ZoomLevel.x1,
      firmwareVersion: 'sim-1.4.0',
      signalStrength: 88,
      updatedAt: _clock.now(),
    );
    _setConnectionState(GlassesConnectionState.connected);
    _eventController.add(BatteryReported(batteryPercent: _battery, charging: false));
    _startBatteryLoop();
  }

  @override
  Future<void> disconnect() async {
    _stopLoops();
    _status = null;
    _setConnectionState(GlassesConnectionState.idle);
  }

  @override
  Future<void> setZoom(ZoomLevel level) async {
    _requireConnected();
    await Future<void>.delayed(latency ~/ 2);
    _status = _status?.copyWith(zoom: level, updatedAt: _clock.now());
    _eventController.add(ZoomReported(level));
  }

  @override
  Future<CapturedFrame> captureFrame({ZoomLevel? zoom}) async {
    _requireConnected();
    await Future<void>.delayed(latency);
    final bytes = await _loadAsset(frameAsset);
    final frame = CapturedFrame(
      bytes: bytes,
      zoom: zoom ?? _status?.zoom ?? ZoomLevel.x1,
      capturedAt: _clock.now(),
      mimeType: 'image/png',
    );
    _eventController.add(FrameCaptured(frame));
    return frame;
  }

  @override
  Future<void> startAudioCapture() async {
    _requireConnected();
    _audioTimer?.cancel();
    _audioTimer = Timer.periodic(const Duration(milliseconds: 100), (timer) {
      if (_disposed) {
        timer.cancel();
        return;
      }
      _eventController.add(AudioChunkReceived(_synthesiseSpeechLikeChunk()));
    });
  }

  @override
  Future<void> stopAudioCapture() async {
    _audioTimer?.cancel();
    _audioTimer = null;
  }

  @override
  Future<MediaTransfer> fetchLatestMedia({bool video = false}) async {
    _requireConnected();
    await Future<void>.delayed(latency);
    final asset = video ? clipAsset : frameAsset;
    final bytes = await _loadAsset(asset);
    final transfer = MediaTransfer(
      transferId: 'sim-${_clock.now().millisecondsSinceEpoch}-${_sequence++}',
      fileName: video ? 'novum_clip.mp4' : 'novum_frame.png',
      mimeType: video ? 'video/mp4' : 'image/png',
      bytes: bytes,
      capturedAt: _clock.now(),
      zoom: _status?.zoom ?? ZoomLevel.x1,
    );
    _eventController.add(MediaReceived(transfer));
    return transfer;
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    _stopLoops();
    await _connectionController.close();
    await _eventController.close();
  }

  void _startBatteryLoop() {
    _batteryTimer?.cancel();
    _batteryTimer = Timer.periodic(batteryInterval, (timer) {
      if (_disposed || _connectionState != GlassesConnectionState.connected) {
        timer.cancel();
        return;
      }
      if (_battery > 0) {
        _battery = (_battery - 1).clamp(0, 100);
      }
      _status = _status?.copyWith(batteryPercent: _battery, updatedAt: _clock.now());
      _eventController.add(BatteryReported(batteryPercent: _battery, charging: false));
    });
  }

  void _stopLoops() {
    _batteryTimer?.cancel();
    _batteryTimer = null;
    _audioTimer?.cancel();
    _audioTimer = null;
  }

  Future<Uint8List> _loadAsset(String key) async {
    final data = await _bundle.load(key);
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }

  /// 100 ms of a soft tone with an envelope, so the speech pipeline has real
  /// audio to send while no one is speaking.
  Uint8List _synthesiseSpeechLikeChunk() {
    const samplesPerChunk = sampleRate ~/ 10;
    final bytes = Uint8List(samplesPerChunk * 2);
    final view = ByteData.sublistView(bytes);
    for (var index = 0; index < samplesPerChunk; index++) {
      _phase += 2 * pi * 180 / sampleRate;
      if (_phase > 2 * pi) {
        _phase -= 2 * pi;
      }
      final envelope = sin(pi * index / samplesPerChunk);
      final sample = (sin(_phase) * 6000 * envelope).round().clamp(-32768, 32767);
      view.setInt16(index * 2, sample, Endian.little);
    }
    return bytes;
  }

  void _requireConnected() {
    _ensureUsable();
    if (_connectionState != GlassesConnectionState.connected) {
      throw const TransportNotConnectedException();
    }
  }

  void _ensureUsable() {
    if (_disposed) {
      throw StateError('This transport has been disposed.');
    }
  }

  void _setConnectionState(GlassesConnectionState state) {
    _connectionState = state;
    if (!_connectionController.isClosed) {
      _connectionController.add(state);
    }
  }
}
