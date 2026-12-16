import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/errors/app_failure.dart';
import '../core/providers.dart';
import '../features/auth/presentation/auth_controller.dart';
import '../features/auth/presentation/login_screen.dart';
import '../shared/widgets/nv.dart';
import '../shared/widgets/status_views.dart';
import 'root_shell.dart';
import 'theme.dart';

/// The application.
///
/// It answers one question before anything else: is somebody signed in? While
/// the saved session is being restored it shows a calm splash, and a session
/// that cannot be restored lands on the sign-in screen with the reason.
class NovumApp extends ConsumerWidget {
  const NovumApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(appConfigProvider);
    final auth = ref.watch(authControllerProvider);

    return MaterialApp(
      title: config.appName,
      debugShowCheckedModeBanner: false,
      theme: NovumTheme.light(),
      darkTheme: NovumTheme.dark(),
      // The product lives in the street and in dim rooms; the dark set is the
      // one it is designed for.
      themeMode: ThemeMode.dark,
      localizationsDelegates: const <LocalizationsDelegate<Object>>[
        GlobalMaterialLocalizations.delegate,
        DefaultWidgetsLocalizations.delegate,
      ],
      supportedLocales: const <Locale>[Locale('en'), Locale('ar')],
      home: auth.when(
        loading: () => const _Splash(),
        error: (error, stackTrace) => Scaffold(
          body: FailureView(
            failure: error is AppFailure
                ? error
                : AppFailure.fromException(error).withMessage('Your session could not be restored. Please sign in again.'),
            onSignIn: () => ref.invalidate(authControllerProvider),
          ),
        ),
        data: (user) => user == null ? const LoginScreen() : const RootShell(),
      ),
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    final palette = NvPalette.of(context);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: Center(
        child: NvAppear(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              NvGlow(
                size: 200,
                child: NvGlassesMark(size: 84, color: palette.ink),
              ),
              const SizedBox(height: 8),
              Text('Novum Eye', style: text.titleMedium),
              const SizedBox(height: 22),
              SizedBox(
                width: 96,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: const LinearProgressIndicator(minHeight: 3),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
