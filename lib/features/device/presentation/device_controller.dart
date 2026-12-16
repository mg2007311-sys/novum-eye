import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/providers.dart';
import '../../../core/security/permission_service.dart';
import '../data/ble_glasses_transport.dart';
import '../data/mock_glasses_transport.dart';
import '../domain/device_models.dart';
import '../domain/glasses_transport.dart';

/// The transport the rest of the app talks to.
///
/// One place decides whether the app is running against the simulator or real
/// hardware, which is what makes the mock usable in development without a
/// single `if (isMock)` in the screens.
final glassesTransportProvider = Provider<GlassesTransport>((ref) {
  final config = ref.watch(appConfigProvider);
  final clock = ref.watch(clockProvider);
  final logger = ref.watch(appLoggerProvider);
  final GlassesTransport transport = config.useMockGlasses
      ? MockGlassesTransport(clock: clock)
      : BleGlassesTransport(clock: clock, logger: logger);
  ref.onDispose(() => unawaited(transport.dispose()));
  return transport;
});

@immutable
class DeviceState {
  const DeviceState({
    this.connection = GlassesConnectionState.idle,
    this.devices = const <GlassesDevice>[],
    this.status,
    this.failure,
    this.isScanning = false,
    this.isCapturing = false,
    this.isFetchingMedia = false,
    this.lastFrame,
    this.connectedDevice,
  });

  final GlassesConnectionState connection;
  final List<GlassesDevice> devices;
  final GlassesStatus? status;
  final AppFailure? failure;
  final bool isScanning;
  final bool isCapturing;
  final bool isFetchingMedia;
  final CapturedFrame? lastFrame;
  final GlassesDevice? connectedDevice;

  bool get isConnected => connection == GlassesConnectionState.connected;

  bool get isBusy =>
      connection == GlassesConnectionState.connecting ||
      connection == GlassesConnectionState.reconnecting ||
      isScanning ||
      isCapturing ||
      isFetchingMedia;

  DeviceState copyWith({
    GlassesConnectionState? connection,
    List<GlassesDevice>? devices,
    GlassesStatus? status,
    AppFailure? failure,
    bool clearFailure = false,
    bool? isScanning,
    bool? isCapturing,
    bool? isFetchingMedia,
    CapturedFrame? lastFrame,
    GlassesDevice? connectedDevice,
    bool clearDevice = false,
  }) {
    return DeviceState(
      connection: connection ?? this.connection,
      devices: devices ?? this.devices,
      status: status ?? this.status,
      failure: clearFailure ? null : (failure ?? this.failure),
      isScanning: isScanning ?? this.isScanning,
      isCapturing: isCapturing ?? this.isCapturing,
      isFetchingMedia: isFetchingMedia ?? this.isFetchingMedia,
      lastFrame: lastFrame ?? this.lastFrame,
      connectedDevice: clearDevice ? null : (connectedDevice ?? this.connectedDevice),
    );
  }
}

class DeviceController extends Notifier<DeviceState> {
  StreamSubscription<GlassesEvent>? _events;
  StreamSubscription<GlassesConnectionState>? _connections;

  GlassesTransport get _transport => ref.read(glassesTransportProvider);

  @override
  DeviceState build() {
    final transport = ref.watch(glassesTransportProvider);
    _events = transport.events.listen(_onEvent);
    _connections = transport.connectionStates.listen((connection) {
      state = state.copyWith(
        connection: connection,
        status: transport.status,
        clearDevice: connection == GlassesConnectionState.idle,
      );
    });
    ref.onDispose(() {
      unawaited(_events?.cancel());
      unawaited(_connections?.cancel());
    });
    return DeviceState(connection: transport.connectionState, status: transport.status);
  }

  Future<void> scan() async {
    final permission = await ref.read(permissionServiceProvider).ensureBluetooth();
    if (permission != PermissionOutcome.granted) {
      state = state.copyWith(failure: _permissionFailure(permission, 'Bluetooth'));
      return;
    }
    state = state.copyWith(isScanning: true, clearFailure: true);
    try {
      final devices = await _transport.scan();
      state = state.copyWith(devices: devices, isScanning: false);
      if (devices.isEmpty) {
        state = state.copyWith(
          failure: const AppFailure(
            kind: FailureKind.hardware,
            message: 'No glasses found nearby. Check that they are switched on and close to this device.',
          ),
        );
      }
    } on Object catch (error) {
      state = state.copyWith(isScanning: false, failure: AppFailure.fromException(error));
    }
  }

  Future<void> connect(GlassesDevice device) async {
    state = state.copyWith(clearFailure: true, connectedDevice: device);
    try {
      await _transport.connect(device);
      state = state.copyWith(
        connection: GlassesConnectionState.connected,
        status: _transport.status,
        connectedDevice: device,
        devices: const <GlassesDevice>[],
      );
    } on Object catch (error) {
      state = state.copyWith(
        connection: GlassesConnectionState.failed,
        clearDevice: true,
        failure: AppFailure.fromException(error).withMessage(
          'Could not connect to the glasses. Bring them closer and try again.',
        ),
      );
    }
  }

  Future<void> disconnect() async {
    try {
      await _transport.disconnect();
      state = state.copyWith(connection: GlassesConnectionState.idle, clearDevice: true);
    } on Object catch (error) {
      state = state.copyWith(failure: AppFailure.fromException(error));
    }
  }

  Future<void> setZoom(ZoomLevel level) async {
    try {
      await _transport.setZoom(level);
      state = state.copyWith(status: _transport.status, clearFailure: true);
    } on Object catch (error) {
      state = state.copyWith(failure: AppFailure.fromException(error));
    }
  }

  /// Captures one still frame and keeps it for the assistant to attach.
  Future<CapturedFrame?> captureFrame() async {
    state = state.copyWith(isCapturing: true, clearFailure: true);
    try {
      final frame = await _transport.captureFrame();
      state = state.copyWith(isCapturing: false, lastFrame: frame, status: _transport.status);
      return frame;
    } on Object catch (error) {
      state = state.copyWith(isCapturing: false, failure: AppFailure.fromException(error));
      return null;
    }
  }

  /// Pulls the newest photo or video off the glasses. The gallery saves it as
  /// soon as the transport reports it.
  Future<void> fetchLatestMedia({bool video = false}) async {
    state = state.copyWith(isFetchingMedia: true, clearFailure: true);
    try {
      await _transport.fetchLatestMedia(video: video);
      state = state.copyWith(isFetchingMedia: false);
    } on Object catch (error) {
      state = state.copyWith(isFetchingMedia: false, failure: AppFailure.fromException(error));
    }
  }

  void dismissFailure() => state = state.copyWith(clearFailure: true);

  void _onEvent(GlassesEvent event) {
    switch (event) {
      case BatteryReported():
      case ZoomReported():
        state = state.copyWith(status: _transport.status);
      case FrameCaptured(:final frame):
        state = state.copyWith(lastFrame: frame);
      case MediaReceived():
        state = state.copyWith(isFetchingMedia: false);
      case AudioChunkReceived():
        break;
      case GlassesFault(:final message):
        state = state.copyWith(
          failure: AppFailure(kind: FailureKind.hardware, message: message),
        );
    }
  }

  AppFailure _permissionFailure(PermissionOutcome outcome, String feature) {
    if (outcome == PermissionOutcome.permanentlyDenied) {
      return AppFailure(
        kind: FailureKind.permission,
        message: '$feature permission is turned off for Novum Eye. Turn it on in settings to continue.',
      );
    }
    return AppFailure(
      kind: FailureKind.permission,
      message: 'Novum Eye needs $feature permission for this. Allow it and try again.',
    );
  }
}

final deviceControllerProvider = NotifierProvider<DeviceController, DeviceState>(DeviceController.new);
