import 'package:flutter/foundation.dart';

/// Where the glasses connection stands.
enum GlassesConnectionState { idle, scanning, connecting, connected, reconnecting, failed }

/// A pair of glasses the app can see, or the built-in simulator.
@immutable
class GlassesDevice {
  const GlassesDevice({
    required this.id,
    required this.name,
    required this.rssi,
    this.firmwareVersion,
    this.isSimulated = false,
  });

  /// The transport identifier: a BLE device id, or `simulator` for the mock.
  final String id;
  final String name;
  final int rssi;
  final String? firmwareVersion;
  final bool isSimulated;

  @override
  String toString() => 'GlassesDevice($id, simulated: $isSimulated)';
}

/// The zoom steps the hardware supports. 1x is the wide view, 5x and 10x are
/// the optical steps the product is built around.
enum ZoomLevel {
  x1(1),
  x5(5),
  x10(10);

  const ZoomLevel(this.factor);

  final int factor;

  String get label => '${factor}x';

  static ZoomLevel fromFactor(int factor) {
    for (final level in ZoomLevel.values) {
      if (level.factor == factor) {
        return level;
      }
    }
    return ZoomLevel.x1;
  }
}

/// A snapshot of the glasses' telemetry.
@immutable
class GlassesStatus {
  const GlassesStatus({
    required this.batteryPercent,
    required this.charging,
    required this.zoom,
    required this.firmwareVersion,
    required this.signalStrength,
    required this.updatedAt,
  });

  final int batteryPercent;
  final bool charging;
  final ZoomLevel zoom;
  final String firmwareVersion;
  final int signalStrength;
  final DateTime updatedAt;

  GlassesStatus copyWith({
    int? batteryPercent,
    bool? charging,
    ZoomLevel? zoom,
    String? firmwareVersion,
    int? signalStrength,
    DateTime? updatedAt,
  }) {
    return GlassesStatus(
      batteryPercent: batteryPercent ?? this.batteryPercent,
      charging: charging ?? this.charging,
      zoom: zoom ?? this.zoom,
      firmwareVersion: firmwareVersion ?? this.firmwareVersion,
      signalStrength: signalStrength ?? this.signalStrength,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

/// A frame the glasses just captured.
@immutable
class CapturedFrame {
  const CapturedFrame({
    required this.bytes,
    required this.zoom,
    required this.capturedAt,
    required this.mimeType,
  });

  final Uint8List bytes;
  final ZoomLevel zoom;
  final DateTime capturedAt;
  final String mimeType;
}

/// A photo or a video moving from the glasses to the phone.
@immutable
class MediaTransfer {
  const MediaTransfer({
    required this.transferId,
    required this.fileName,
    required this.mimeType,
    required this.bytes,
    required this.capturedAt,
    required this.zoom,
  });

  final String transferId;
  final String fileName;
  final String mimeType;
  final Uint8List bytes;
  final DateTime capturedAt;
  final ZoomLevel zoom;

  bool get isVideo => mimeType.startsWith('video/');
}

/// Everything the glasses can tell the app.
@immutable
sealed class GlassesEvent {
  const GlassesEvent();
}

class BatteryReported extends GlassesEvent {
  const BatteryReported({required this.batteryPercent, required this.charging});

  final int batteryPercent;
  final bool charging;
}

class ZoomReported extends GlassesEvent {
  const ZoomReported(this.zoom);

  final ZoomLevel zoom;
}

class FrameCaptured extends GlassesEvent {
  const FrameCaptured(this.frame);

  final CapturedFrame frame;
}

class MediaReceived extends GlassesEvent {
  const MediaReceived(this.media);

  final MediaTransfer media;
}

class AudioChunkReceived extends GlassesEvent {
  const AudioChunkReceived(this.pcm16);

  /// Little-endian 16-bit mono PCM at 16 kHz.
  final Uint8List pcm16;
}

class GlassesFault extends GlassesEvent {
  const GlassesFault({required this.code, required this.message});

  final String code;
  final String message;
}
