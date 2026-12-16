import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novum_eye/core/providers.dart';
import 'package:novum_eye/features/auth/data/mock_auth_repository.dart';
import 'package:novum_eye/features/auth/presentation/auth_controller.dart';
import 'package:novum_eye/features/auth/presentation/login_screen.dart';

import '../support/fakes.dart';

Widget wrap(ProviderContainer container) {
  return UncontrolledProviderScope(
    container: container,
    child: MaterialApp(home: const LoginScreen()),
  );
}

ProviderContainer buildContainer() {
  final container = ProviderContainer(
    overrides: [
      appConfigProvider.overrideWithValue(testConfig()),
      authRepositoryProvider.overrideWithValue(MockAuthRepository(clock: fixedClock())),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  testWidgets('shows the app name and the demo notice', (tester) async {
    await tester.pumpWidget(wrap(buildContainer()));
    await tester.pumpAndSettle();

    expect(find.text('Novum Eye'), findsOneWidget);
    expect(find.textContaining('Demo mode'), findsOneWidget);
  });

  testWidgets('explains an empty email before sending anything', (tester) async {
    await tester.pumpWidget(wrap(buildContainer()));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('Enter your email address.'), findsOneWidget);
  });

  testWidgets('explains a short password', (tester) async {
    await tester.pumpWidget(wrap(buildContainer()));
    await tester.enterText(find.widgetWithText(TextFormField, 'Email'), 'mostafa@example.com');
    await tester.enterText(find.widgetWithText(TextFormField, 'Password'), 'short');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('Passwords are at least 8 characters.'), findsOneWidget);
  });

  testWidgets('signs in with valid details', (tester) async {
    final container = buildContainer();
    await tester.pumpWidget(wrap(container));
    // One settled frame first: a field only accepts typed text once its input
    // connection is open, and the first frame after pumpWidget is not enough.
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextFormField, 'Email'), 'mostafa@example.com');
    await tester.enterText(find.widgetWithText(TextFormField, 'Password'), 'a-good-password');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    final user = container.read(authControllerProvider).value;
    expect(user?.email, 'mostafa@example.com');
  });
}
