import 'package:flutter/foundation.dart';

import '../../device/domain/device_models.dart';

enum AudioOutput { phone, glasses }

/// Everything a person can choose about how the app behaves.
///
/// These are preferences, not secrets: they live in ordinary storage. Anything
/// that grants access lives in secure storage instead.
@immutable
class UserSettings {
  const UserSettings({
    this.defaultZoom = ZoomLevel.x1,
    this.audioOutput = AudioOutput.phone,
    this.saveMediaAutomatically = true,
    this.shareDiagnostics = false,
    this.hapticFeedback = true,
  });

  factory UserSettings.fromJson(Map<String, dynamic> json) {
    final zoomFactor = json['default_zoom'];
    return UserSettings(
      defaultZoom: zoomFactor is num ? ZoomLevel.fromFactor(zoomFactor.toInt()) : ZoomLevel.x1,
      audioOutput: json['audio_output'] == AudioOutput.glasses.name ? AudioOutput.glasses : AudioOutput.phone,
      saveMediaAutomatically: json['save_media'] as bool? ?? true,
      shareDiagnostics: json['share_diagnostics'] as bool? ?? false,
      hapticFeedback: json['haptics'] as bool? ?? true,
    );
  }

  final ZoomLevel defaultZoom;
  final AudioOutput audioOutput;
  final bool saveMediaAutomatically;

  /// Off by default: nothing leaves the device unless the person turns it on.
  final bool shareDiagnostics;
  final bool hapticFeedback;

  UserSettings copyWith({
    ZoomLevel? defaultZoom,
    AudioOutput? audioOutput,
    bool? saveMediaAutomatically,
    bool? shareDiagnostics,
    bool? hapticFeedback,
  }) {
    return UserSettings(
      defaultZoom: defaultZoom ?? this.defaultZoom,
      audioOutput: audioOutput ?? this.audioOutput,
      saveMediaAutomatically: saveMediaAutomatically ?? this.saveMediaAutomatically,
      shareDiagnostics: shareDiagnostics ?? this.shareDiagnostics,
      hapticFeedback: hapticFeedback ?? this.hapticFeedback,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'default_zoom': defaultZoom.factor,
        'audio_output': audioOutput.name,
        'save_media': saveMediaAutomatically,
        'share_diagnostics': shareDiagnostics,
        'haptics': hapticFeedback,
      };
}
