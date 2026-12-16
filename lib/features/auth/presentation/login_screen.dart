import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/providers.dart';
import '../../../shared/responsive/breakpoints.dart';
import '../../../shared/widgets/nv.dart';
import '../domain/auth_repository.dart';
import 'auth_controller.dart';

/// The way into the app.
///
/// One column at every size, because a form reads best in one column; on a wide
/// window it is centred and capped rather than stretched across a laptop screen.
/// The page is one mark, one sentence, two fields and one button.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  String? _formError;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _formError = null);
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    final success = await ref.read(authControllerProvider.notifier).signIn(
          email: _emailController.text,
          password: _passwordController.text,
        );
    if (!mounted || success) {
      return;
    }
    final error = ref.read(authControllerProvider).error;
    setState(() {
      _formError = error is AppFailure
          ? error.message
          : 'Sign-in failed. Check your details and try again.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = NvPalette.of(context);
    final text = Theme.of(context).textTheme;
    final isBusy = ref.watch(authControllerProvider).isLoading;
    final config = ref.watch(appConfigProvider);
    final window = Breakpoints.of(context);
    // A short window (a laptop with the browser at half height, a phone in
    // landscape) keeps the whole form on one screen instead of pushing the
    // button below the fold.
    final isShort = MediaQuery.sizeOf(context).height < 720;
    final heroSize = isShort ? 132.0 : 236.0;
    final logoWidth = isShort ? 118.0 : 170.0;

    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0, -0.9),
            radius: 0.95,
            colors: <Color>[palette.glow.withValues(alpha: 0.34), palette.background],
            stops: const <double>[0, 0.62],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: window == WindowClass.compact ? 22 : 32,
                vertical: isShort ? 18 : 36,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      NvAppear(
                        child: Column(
                          children: <Widget>[
                            NvGlow(
                              size: heroSize,
                              child: NvLogo(width: logoWidth),
                            ),
                            Text(
                              config.appName,
                              textAlign: TextAlign.center,
                              style: isShort ? text.headlineMedium : text.displayMedium,
                            ),
                            SizedBox(height: isShort ? 6 : 10),
                            Text(
                              'Sign in to pair your glasses and talk to the assistant.',
                              textAlign: TextAlign.center,
                              style: text.bodyMedium?.copyWith(color: palette.inkMuted),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: isShort ? 18 : 36),
                      NvAppear(
                        index: 1,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            TextFormField(
                              controller: _emailController,
                              keyboardType: TextInputType.emailAddress,
                              autofillHints: const <String>[AutofillHints.email],
                              textInputAction: TextInputAction.next,
                              enabled: !isBusy,
                              style: text.bodyLarge,
                              decoration: const InputDecoration(labelText: 'Email'),
                              validator: (value) => CredentialRules.validateEmail(value ?? '')?.message,
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _passwordController,
                              obscureText: _obscurePassword,
                              autofillHints: const <String>[AutofillHints.password],
                              textInputAction: TextInputAction.done,
                              enabled: !isBusy,
                              style: text.bodyLarge,
                              decoration: InputDecoration(
                                labelText: 'Password',
                                suffixIcon: IconButton(
                                  onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                                  icon: Icon(
                                    _obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                                    size: 20,
                                  ),
                                  tooltip: _obscurePassword ? 'Show password' : 'Hide password',
                                ),
                              ),
                              validator: (value) => CredentialRules.validatePassword(value ?? '')?.message,
                              onFieldSubmitted: (_) {
                                if (!isBusy) {
                                  _submit();
                                }
                              },
                            ),
                            if (_formError != null) ...<Widget>[
                              const SizedBox(height: 14),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                                decoration: BoxDecoration(
                                  color: palette.danger.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: palette.danger.withValues(alpha: 0.28)),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Icon(Icons.error_outline_rounded, size: 18, color: palette.danger),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        _formError!,
                                        style: text.bodySmall?.copyWith(color: palette.danger, fontSize: 13),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            SizedBox(height: isShort ? 18 : 24),
                            FilledButton(
                              onPressed: isBusy ? null : _submit,
                              child: isBusy
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : const Text('Sign in'),
                            ),
                          ],
                        ),
                      ),
                      if (config.useMockBackend) ...<Widget>[
                        SizedBox(height: isShort ? 18 : 28),
                        NvAppear(
                          index: 2,
                          child: Container(
                            padding: EdgeInsets.all(isShort ? 12 : 16),
                            decoration: BoxDecoration(
                              color: palette.surface.withValues(alpha: 0.6),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: palette.hairline),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Icon(Icons.science_outlined, size: 18, color: palette.inkMuted),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    'Demo mode: the Novum backend is not connected in this build, so any valid email with an 8-character password signs you in on this device only.',
                                    style: text.bodySmall?.copyWith(
                                      color: palette.inkMuted,
                                      fontSize: isShort ? 11.5 : null,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
