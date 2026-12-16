import 'package:flutter_test/flutter_test.dart';
import 'package:novum_eye/features/device/data/mock_glasses_transport.dart';
import 'package:novum_eye/features/device/domain/device_models.dart';
import 'package:novum_eye/features/device/domain/glasses_transport.dart';

import '../support/fakes.dart';

void main() {
  late MockGlassesTransport transport;

  setUp(() {
    transport = MockGlassesTransport(
      bundle: FakeAssetBundle(),
      clock: fixedClock(),
      latency: Duration.zero,
    );
  });

  tearDown(() async {
    await transport.dispose();
  });

  test('advertises the simulator and connects to it', () async {
    final devices = await transport.scan();
    expect(devices, hasLength(1));
    expect(devices.single.isSimulated, isTrue);
    expect(devices.single.name, contains('simulator'));

    await transport.connect(devices.single);
    expect(transport.connectionState, GlassesConnectionState.connected);
    expect(transport.status?.batteryPercent, 82);
    expect(transport.status?.zoom, ZoomLevel.x1);
  });

  test('refuses to connect to a device that is not the simulator', () async {
    expect(
      () => transport.connect(const GlassesDevice(id: 'aa:bb', name: 'Novum Eye', rssi: -50)),
      throwsA(isA<StateError>()),
    );
  });

  test('changes zoom and reports it', () async {
    final device = (await transport.scan()).single;
    await transport.connect(device);

    final events = <GlassesEvent>[];
    final subscription = transport.events.listen(events.add);
    addTearDown(subscription.cancel);

    await transport.setZoom(ZoomLevel.x10);
    await Future<void>.delayed(Duration.zero);

    expect(transport.status?.zoom, ZoomLevel.x10);
    expect(events.whereType<ZoomReported>().single.zoom, ZoomLevel.x10);
  });

  test('captures a frame at the current zoom', () async {
    final device = (await transport.scan()).single;
    await transport.connect(device);
    await transport.setZoom(ZoomLevel.x5);

    final frame = await transport.captureFrame();
    expect(frame.bytes, isNotEmpty);
    expect(frame.mimeType, 'image/png');
    expect(frame.zoom, ZoomLevel.x5);
  });

  test('hands over the latest photo and the latest video', () async {
    final device = (await transport.scan()).single;
    await transport.connect(device);

    final photo = await transport.fetchLatestMedia();
    expect(photo.isVideo, isFalse);
    expect(photo.mimeType, 'image/png');

    final video = await transport.fetchLatestMedia(video: true);
    expect(video.isVideo, isTrue);
    expect(video.mimeType, 'video/mp4');
  });

  test('streams audio chunks while capture is on', () async {
    final device = (await transport.scan()).single;
    await transport.connect(device);

    final chunks = <AudioChunkReceived>[];
    final subscription = transport.events.listen((event) {
      if (event is AudioChunkReceived) {
        chunks.add(event);
      }
    });
    addTearDown(subscription.cancel);

    await transport.startAudioCapture();
    await Future<void>.delayed(const Duration(milliseconds: 260));
    await transport.stopAudioCapture();

    expect(chunks, isNotEmpty);
    expect(chunks.first.pcm16.lengthInBytes, 3200);
  });

  test('refuses commands while disconnected', () async {
    expect(() => transport.setZoom(ZoomLevel.x5), throwsA(isA<TransportNotConnectedException>()));
  });

  test('stops reporting telemetry after disconnecting', () async {
    final device = (await transport.scan()).single;
    await transport.connect(device);
    await transport.disconnect();
    expect(transport.connectionState, GlassesConnectionState.idle);
    expect(transport.status, isNull);
  });
}
