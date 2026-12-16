import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novum_eye/core/errors/app_failure.dart';
import 'package:novum_eye/core/providers.dart';
import 'package:novum_eye/core/security/permission_service.dart';
import 'package:novum_eye/features/device/data/mock_glasses_transport.dart';
import 'package:novum_eye/features/device/domain/device_models.dart';
import 'package:novum_eye/features/device/presentation/device_controller.dart';

import '../support/fakes.dart';

ProviderContainer buildContainer({PermissionService permissions = const GrantingPermissionService()}) {
  final container = ProviderContainer(
    overrides: [
      appConfigProvider.overrideWithValue(testConfig()),
      permissionServiceProvider.overrideWithValue(permissions),
      glassesTransportProvider.overrideWith(
        (ref) => MockGlassesTransport(
          bundle: FakeAssetBundle(),
          clock: fixedClock(),
          latency: Duration.zero,
        ),
      ),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test('starts disconnected', () {
    final container = buildContainer();
    final state = container.read(deviceControllerProvider);
    expect(state.connection, GlassesConnectionState.idle);
    expect(state.isConnected, isFalse);
  });

  test('scans, connects and reports telemetry', () async {
    final container = buildContainer();
    final controller = container.read(deviceControllerProvider.notifier);

    await controller.scan();
    var state = container.read(deviceControllerProvider);
    expect(state.devices, hasLength(1));
    expect(state.isScanning, isFalse);

    await controller.connect(state.devices.first);
    state = container.read(deviceControllerProvider);
    expect(state.isConnected, isTrue);
    expect(state.status?.batteryPercent, 82);
    expect(state.connectedDevice?.isSimulated, isTrue);
  });

  test('captures a frame and keeps it for the assistant', () async {
    final container = buildContainer();
    final controller = container.read(deviceControllerProvider.notifier);
    await controller.scan();
    await controller.connect(container.read(deviceControllerProvider).devices.first);

    final frame = await controller.captureFrame();
    expect(frame, isNotNull);
    expect(container.read(deviceControllerProvider).lastFrame, isNotNull);
  });

  test('surfaces a failure instead of throwing when disconnected', () async {
    final container = buildContainer();
    final controller = container.read(deviceControllerProvider.notifier);

    final frame = await controller.captureFrame();
    expect(frame, isNull);
    expect(container.read(deviceControllerProvider).failure, isNotNull);
  });

  test('does not scan when Bluetooth permission is refused', () async {
    final container = buildContainer(permissions: const DenyingPermissionService());
    final controller = container.read(deviceControllerProvider.notifier);

    await controller.scan();
    final state = container.read(deviceControllerProvider);
    expect(state.failure?.kind, FailureKind.permission);
    expect(state.devices, isEmpty);
  });

  test('clears a failure when asked', () async {
    final container = buildContainer();
    final controller = container.read(deviceControllerProvider.notifier);
    await controller.captureFrame();
    expect(container.read(deviceControllerProvider).failure, isNotNull);

    controller.dismissFailure();
    expect(container.read(deviceControllerProvider).failure, isNull);
  });
}
