import 'device_models.dart';

/// The one interface the rest of the app knows about the hardware.
///
/// The simulator, the BLE adapter and, later, a vendor SDK all implement this.
/// Screens, state and the AI pipeline never import a Bluetooth package, so
/// swapping the transport cannot ripple into them.
abstract class GlassesTransport {
  /// `simulator` or `ble`.
  String get id;

  bool get isSimulated;

  GlassesConnectionState get connectionState;

  GlassesStatus? get status;

  Stream<GlassesConnectionState> get connectionStates;

  Stream<GlassesEvent> get events;

  /// Looks for nearby glasses for [timeout], then returns what it found.
  Future<List<GlassesDevice>> scan({Duration timeout});

  Future<void> connect(GlassesDevice device);

  Future<void> disconnect();

  Future<void> setZoom(ZoomLevel level);

  /// Asks the glasses for one still frame and returns the image bytes.
  Future<CapturedFrame> captureFrame({ZoomLevel? zoom});

  /// Starts the microphone on the glasses. Chunks arrive as
  /// [AudioChunkReceived] events.
  Future<void> startAudioCapture();

  Future<void> stopAudioCapture();

  /// Downloads the most recent photo or video held on the glasses.
  Future<MediaTransfer> fetchLatestMedia({bool video = false});

  Future<void> dispose();
}

/// Thrown when the transport is used before it is connected.
class TransportNotConnectedException implements Exception {
  const TransportNotConnectedException();

  @override
  String toString() => 'TransportNotConnectedException';
}
