import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novum_eye/app/root_shell.dart';
import 'package:novum_eye/core/providers.dart';
import 'package:novum_eye/core/security/permission_service.dart';
import 'package:novum_eye/features/assistant/presentation/assistant_controller.dart';
import 'package:novum_eye/features/device/data/mock_glasses_transport.dart';
import 'package:novum_eye/features/device/presentation/device_controller.dart';
import 'package:novum_eye/features/gallery/data/media_store.dart';
import 'package:novum_eye/features/gallery/presentation/gallery_controller.dart';
import 'package:novum_eye/features/settings/data/settings_repository.dart';
import 'package:novum_eye/features/settings/presentation/settings_controller.dart';

import '../support/fakes.dart';

void main() {
  late Directory mediaRoot;

  setUp(() {
    mediaRoot = Directory.systemTemp.createTempSync('novum-shell');
  });

  tearDown(() {
    if (mediaRoot.existsSync()) {
      mediaRoot.deleteSync(recursive: true);
    }
  });

  Widget wrap() {
    return ProviderScope(
      overrides: [
        appConfigProvider.overrideWithValue(testConfig()),
        permissionServiceProvider.overrideWithValue(const GrantingPermissionService()),
        glassesTransportProvider.overrideWith(
          (ref) => MockGlassesTransport(
            bundle: FakeAssetBundle(),
            clock: fixedClock(),
            latency: Duration.zero,
          ),
        ),
        phoneAudioCaptureProvider.overrideWithValue(FakeAudioCapture(audio: sampleRecording())),
        audioPlaybackProvider.overrideWithValue(FakePlayback()),
        assistantRepositoryProvider.overrideWithValue(FakeAssistantRepository()),
        mediaRepositoryProvider.overrideWithValue(
          FileMediaStore(rootDirectory: () async => mediaRoot),
        ),
        settingsRepositoryProvider.overrideWithValue(InMemorySettingsRepository()),
      ],
      child: const MaterialApp(home: RootShell()),
    );
  }

  testWidgets('uses a bottom bar on a phone', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.text('Glasses'), findsWidgets);
  });

  testWidgets('uses a rail on a desktop window', (tester) async {
    tester.view.physicalSize = const Size(1440 * 2, 900 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('moves between pages', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();

    expect(find.text('Account'), findsOneWidget);
  });
}
