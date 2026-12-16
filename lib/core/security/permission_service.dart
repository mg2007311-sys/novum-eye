import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

/// The state of one OS permission the app needs.
enum PermissionOutcome { granted, denied, permanentlyDenied, restricted }

/// Asks the operating system for the permissions the app needs, and only at
/// the moment a feature needs them.
///
/// Bluetooth is asked for when the person opens the glasses screen, the
/// microphone when they hold the talk button, the camera when they attach a
/// photo. Nothing is requested at first launch.
abstract class PermissionService {
  Future<PermissionOutcome> ensureBluetooth();

  Future<PermissionOutcome> ensureMicrophone();

  Future<PermissionOutcome> ensureCamera();

  Future<bool> openSettings();
}

class DevicePermissionService implements PermissionService {
  const DevicePermissionService();

  @override
  Future<PermissionOutcome> ensureBluetooth() async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      final scan = await Permission.bluetoothScan.request();
      final connect = await Permission.bluetoothConnect.request();
      return _merge(<PermissionStatus>[scan, connect]);
    }
    if (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.macOS) {
      return _map(await Permission.bluetooth.request());
    }
    return PermissionOutcome.granted;
  }

  @override
  Future<PermissionOutcome> ensureMicrophone() async => _map(await Permission.microphone.request());

  @override
  Future<PermissionOutcome> ensureCamera() async => _map(await Permission.camera.request());

  @override
  Future<bool> openSettings() => openAppSettings();

  static PermissionOutcome _merge(List<PermissionStatus> statuses) {
    var worst = PermissionOutcome.granted;
    for (final status in statuses) {
      final mapped = _map(status);
      if (mapped == PermissionOutcome.permanentlyDenied) {
        return mapped;
      }
      if (mapped != PermissionOutcome.granted) {
        worst = mapped;
      }
    }
    return worst;
  }

  static PermissionOutcome _map(PermissionStatus status) {
    if (status.isGranted || status.isLimited || status.isProvisional) {
      return PermissionOutcome.granted;
    }
    if (status.isPermanentlyDenied) {
      return PermissionOutcome.permanentlyDenied;
    }
    if (status.isRestricted) {
      return PermissionOutcome.restricted;
    }
    return PermissionOutcome.denied;
  }
}

/// Used by the simulator and by widget tests, where the OS has nothing to ask.
class GrantingPermissionService implements PermissionService {
  const GrantingPermissionService();

  @override
  Future<PermissionOutcome> ensureBluetooth() async => PermissionOutcome.granted;

  @override
  Future<PermissionOutcome> ensureMicrophone() async => PermissionOutcome.granted;

  @override
  Future<PermissionOutcome> ensureCamera() async => PermissionOutcome.granted;

  @override
  Future<bool> openSettings() async => true;
}
