import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/platform/clock.dart';
import '../domain/device_models.dart';
import '../domain/glasses_transport.dart';
import 'novum_protocol.dart';

/// The adapter that talks to a physical pair of Novum Eye glasses.
///
/// It owns the BLE session, turns packets into domain events and keeps the
/// reconnect policy in one place. Nothing above this file imports a Bluetooth
/// package, so a vendor SDK can replace this class without touching the app.
class BleGlassesTransport implements GlassesTransport {
  BleGlassesTransport({
    Clock clock = const SystemClock(),
    AppLogger? logger,
    this.packetTimeout = const Duration(seconds: 12),
  })  : _clock = clock,
        _logger = logger ?? AppLogger.instance;

  static final Guid serviceUuid = Guid('7a1c0001-4e6f-7675-6d00-000000000001');
  static final Guid controlCharacteristicUuid = Guid('7a1c0001-4e6f-7675-6d00-000000000002');
  static final Guid telemetryCharacteristicUuid = Guid('7a1c0001-4e6f-7675-6d00-000000000003');
  static final Guid audioCharacteristicUuid = Guid('7a1c0001-4e6f-7675-6d00-000000000004');
  static final Guid mediaCharacteristicUuid = Guid('7a1c0001-4e6f-7675-6d00-000000000005');

  static const int maxReconnectAttempts = 3;

  final Clock _clock;
  final AppLogger _logger;
  final Duration packetTimeout;

  final StreamController<GlassesConnectionState> _connectionController =
      StreamController<GlassesConnectionState>.broadcast();
  final StreamController<GlassesEvent> _eventController = StreamController<GlassesEvent>.broadcast();
  final MediaChunkAssembler _assembler = MediaChunkAssembler();

  final List<StreamSubscription<List<int>>> _packetSubscriptions = <StreamSubscription<List<int>>>[];
  StreamSubscription<BluetoothConnectionState>? _connectionSubscription;

  BluetoothDevice? _device;
  BluetoothCharacteristic? _control;
  GlassesConnectionState _connectionState = GlassesConnectionState.idle;
  GlassesStatus? _status;
  Completer<CapturedFrame>? _pendingFrame;
  Completer<MediaTransfer>? _pendingMedia;
  Map<String, dynamic> _pendingMediaMeta = <String, dynamic>{};
  int _sequence = 0;
  bool _disposed = false;
  bool _keepConnected = false;

  @override
  String get id => 'ble';

  @override
  bool get isSimulated => false;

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
    final found = <String, GlassesDevice>{};
    final subscription = FlutterBluePlus.scanResults.listen((results) {
      for (final result in results) {
        final name = result.device.platformName;
        final advertisesNovum = result.advertisementData.serviceUuids.contains(serviceUuid);
        if (!advertisesNovum && !name.startsWith('Novum')) {
          continue;
        }
        found[result.device.remoteId.str] = GlassesDevice(
          id: result.device.remoteId.str,
          name: name.isEmpty ? 'Novum Eye' : name,
          rssi: result.rssi,
        );
      }
    });
    try {
      await FlutterBluePlus.startScan(withServices: <Guid>[serviceUuid], timeout: timeout);
      await Future<void>.delayed(timeout);
    } finally {
      await subscription.cancel();
      await FlutterBluePlus.stopScan();
    }
    _setConnectionState(_connectionState == GlassesConnectionState.connected
        ? GlassesConnectionState.connected
        : GlassesConnectionState.idle);
    return found.values.toList(growable: false);
  }

  @override
  Future<void> connect(GlassesDevice device) async {
    _ensureUsable();
    if (device.isSimulated) {
      throw StateError('The BLE adapter cannot connect to the simulator.');
    }
    _setConnectionState(GlassesConnectionState.connecting);
    _keepConnected = true;
    try {
      final target = BluetoothDevice.fromId(device.id);
      _device = target;
      await target.connect(
        // Novum is a commercial product, so FlutterBluePlus needs its paid
        // commercial licence before release; see the plan's licensing note.
        license: License.commercial,
        timeout: const Duration(seconds: 15),
      );
      await _connectionSubscription?.cancel();
      _connectionSubscription = target.connectionState.listen(_onConnectionState);
      await _discover(target);
      _setConnectionState(GlassesConnectionState.connected);
    } on Object catch (error) {
      _logger.error('BLE connect failed', name: 'device', error: error);
      _setConnectionState(GlassesConnectionState.failed);
      rethrow;
    }
  }

  Future<void> _discover(BluetoothDevice device) async {
    final services = await device.discoverServices();
    final novumService = services.where((service) => service.uuid == serviceUuid).firstOrNull;
    if (novumService == null) {
      throw StateError('This device does not expose the Novum service.');
    }
    for (final characteristic in novumService.characteristics) {
      if (characteristic.uuid == controlCharacteristicUuid) {
        _control = characteristic;
      }
    }
    final notifyTargets = novumService.characteristics.where((characteristic) =>
        characteristic.uuid == telemetryCharacteristicUuid ||
        characteristic.uuid == audioCharacteristicUuid ||
        characteristic.uuid == mediaCharacteristicUuid);
    for (final characteristic in notifyTargets) {
      await characteristic.setNotifyValue(true);
      _packetSubscriptions.add(characteristic.onValueReceived.listen(_onPacketBytes));
    }
  }

  @override
  Future<void> disconnect() async {
    _keepConnected = false;
    await _teardown();
    _setConnectionState(GlassesConnectionState.idle);
  }

  @override
  Future<void> setZoom(ZoomLevel level) async {
    await _write(NovumOpcode.setZoom, encodeZoom(level));
    _status = _status?.copyWith(zoom: level, updatedAt: _clock.now());
    _eventController.add(ZoomReported(level));
  }

  @override
  Future<CapturedFrame> captureFrame({ZoomLevel? zoom}) async {
    if (zoom != null) {
      await setZoom(zoom);
    }
    final completer = Completer<CapturedFrame>();
    _pendingFrame = completer;
    await _write(NovumOpcode.captureFrame, Uint8List(0));
    return completer.future.timeout(
      packetTimeout,
      onTimeout: () {
        _pendingFrame = null;
        throw TimeoutException('The glasses did not return a frame.');
      },
    );
  }

  @override
  Future<void> startAudioCapture() => _write(NovumOpcode.audioStart, Uint8List(0));

  @override
  Future<void> stopAudioCapture() => _write(NovumOpcode.audioStop, Uint8List(0));

  @override
  Future<MediaTransfer> fetchLatestMedia({bool video = false}) async {
    final completer = Completer<MediaTransfer>();
    _pendingMedia = completer;
    _pendingMediaMeta = <String, dynamic>{'mime': video ? 'video/mp4' : 'image/jpeg'};
    await _write(NovumOpcode.mediaMeta, Uint8List.fromList(<int>[video ? 1 : 0]));
    return completer.future.timeout(
      packetTimeout,
      onTimeout: () {
        _pendingMedia = null;
        throw TimeoutException('The glasses did not finish sending the file.');
      },
    );
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    _keepConnected = false;
    await _teardown();
    await _connectionController.close();
    await _eventController.close();
  }

  Future<void> _teardown() async {
    for (final subscription in _packetSubscriptions) {
      await subscription.cancel();
    }
    _packetSubscriptions.clear();
    await _connectionSubscription?.cancel();
    _connectionSubscription = null;
    _assembler.reset();
    try {
      await _device?.disconnect();
    } on Object catch (error) {
      _logger.warning('BLE disconnect failed', name: 'device', error: error);
    }
    _device = null;
    _control = null;
    _status = null;
  }

  Future<void> _write(NovumOpcode opcode, Uint8List payload) async {
    final control = _control;
    if (control == null) {
      throw const TransportNotConnectedException();
    }
    final packet = NovumPacket(opcode: opcode, sequence: _sequence++, payload: payload);
    await control.write(packet.encode(), withoutResponse: false);
  }

  void _onPacketBytes(List<int> bytes) {
    try {
      final packet = NovumPacket.decode(Uint8List.fromList(bytes));
      _handlePacket(packet);
    } on NovumProtocolException catch (error) {
      _logger.warning('Dropped a malformed packet: ${error.message}', name: 'device');
    }
  }

  void _handlePacket(NovumPacket packet) {
    switch (packet.opcode) {
      case NovumOpcode.battery:
        final report = decodeBattery(packet.payload);
        _status = (_status ??
                GlassesStatus(
                  batteryPercent: report.percent,
                  charging: report.charging,
                  zoom: ZoomLevel.x1,
                  firmwareVersion: 'unknown',
                  signalStrength: 0,
                  updatedAt: _clock.now(),
                ))
            .copyWith(
          batteryPercent: report.percent,
          charging: report.charging,
          updatedAt: _clock.now(),
        );
        _eventController.add(BatteryReported(batteryPercent: report.percent, charging: report.charging));
      case NovumOpcode.status:
        _applyStatusPacket(packet.payload);
      case NovumOpcode.frameData:
        final bytes = _assembler.add(packet);
        if (bytes != null) {
          final frame = CapturedFrame(
            bytes: bytes,
            zoom: _status?.zoom ?? ZoomLevel.x1,
            capturedAt: _clock.now(),
            mimeType: 'image/jpeg',
          );
          _pendingFrame?.complete(frame);
          _pendingFrame = null;
          _eventController.add(FrameCaptured(frame));
        }
      case NovumOpcode.mediaMeta:
        _pendingMediaMeta = _decodeMeta(packet.payload);
      case NovumOpcode.mediaChunk:
        final bytes = _assembler.add(packet);
        if (bytes != null) {
          final mime = _pendingMediaMeta['mime'] as String? ?? 'image/jpeg';
          final media = MediaTransfer(
            transferId: _pendingMediaMeta['id'] as String? ?? 'ble-media',
            fileName: _pendingMediaMeta['name'] as String? ?? 'novum_media',
            mimeType: mime,
            bytes: bytes,
            capturedAt: _clock.now(),
            zoom: _status?.zoom ?? ZoomLevel.x1,
          );
          _pendingMedia?.complete(media);
          _pendingMedia = null;
          _eventController.add(MediaReceived(media));
        }
      case NovumOpcode.audioChunk:
        _eventController.add(AudioChunkReceived(Uint8List.fromList(packet.payload)));
      case NovumOpcode.fault:
        _eventController.add(GlassesFault(
          code: packet.payload.isEmpty ? 'unknown' : '0x${packet.payload.first.toRadixString(16)}',
          message: 'The glasses reported a problem.',
        ));
      case NovumOpcode.ping:
      case NovumOpcode.setZoom:
      case NovumOpcode.captureFrame:
      case NovumOpcode.audioStart:
      case NovumOpcode.audioStop:
        break;
    }
  }

  void _applyStatusPacket(Uint8List payload) {
    try {
      final decoded = jsonDecode(utf8.decode(payload));
      if (decoded is! Map<String, dynamic>) {
        return;
      }
      final zoomFactor = decoded['zoom'];
      _status = GlassesStatus(
        batteryPercent: (decoded['battery'] as num?)?.toInt() ?? _status?.batteryPercent ?? 0,
        charging: decoded['charging'] == true,
        zoom: zoomFactor is num ? ZoomLevel.fromFactor(zoomFactor.toInt()) : ZoomLevel.x1,
        firmwareVersion: decoded['firmware'] as String? ?? 'unknown',
        signalStrength: (decoded['rssi'] as num?)?.toInt() ?? 0,
        updatedAt: _clock.now(),
      );
    } on FormatException catch (error) {
      _logger.warning('Status packet was not JSON', name: 'device', error: error);
    }
  }

  Map<String, dynamic> _decodeMeta(Uint8List payload) {
    try {
      final decoded = jsonDecode(utf8.decode(payload));
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
    } on FormatException {
      return <String, dynamic>{};
    }
    return <String, dynamic>{};
  }

  Future<void> _onConnectionState(BluetoothConnectionState state) async {
    if (state == BluetoothConnectionState.disconnected) {
      _status = null;
      if (_keepConnected && !_disposed) {
        await _attemptReconnect();
      } else {
        _setConnectionState(GlassesConnectionState.idle);
      }
    }
  }

  Future<void> _attemptReconnect() async {
    final device = _device;
    if (device == null) {
      _setConnectionState(GlassesConnectionState.idle);
      return;
    }
    _setConnectionState(GlassesConnectionState.reconnecting);
    for (var attempt = 1; attempt <= maxReconnectAttempts; attempt++) {
      try {
        await device.connect(license: License.commercial, timeout: const Duration(seconds: 15));
        await _discover(device);
        _setConnectionState(GlassesConnectionState.connected);
        return;
      } on Object catch (error) {
        _logger.warning('Reconnect attempt $attempt failed', name: 'device', error: error);
        await Future<void>.delayed(Duration(seconds: attempt * 2));
      }
    }
    _keepConnected = false;
    _setConnectionState(GlassesConnectionState.failed);
  }

  void _setConnectionState(GlassesConnectionState state) {
    _connectionState = state;
    if (!_connectionController.isClosed) {
      _connectionController.add(state);
    }
  }

  void _ensureUsable() {
    if (_disposed) {
      throw StateError('This transport has been disposed.');
    }
  }
}
