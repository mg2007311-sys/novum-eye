import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/errors/app_failure.dart';
import 'nv.dart';

/// A calm, centred placeholder used while a screen has nothing to show.
class EmptyView extends StatelessWidget {
  const EmptyView({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final palette = NvPalette.of(context);
    final text = Theme.of(context).textTheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              NvGlow(
                size: 148,
                opacity: 0.7,
                child: Icon(icon, size: 40, color: palette.inkMuted),
              ),
              const SizedBox(height: 12),
              Text(title, style: text.titleMedium, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              Text(
                message,
                style: text.bodyMedium?.copyWith(color: palette.inkMuted),
                textAlign: TextAlign.center,
              ),
              if (action != null) ...<Widget>[const SizedBox(height: 22), action!],
            ],
          ),
        ),
      ),
    );
  }
}

/// Shows a failure with the one action that can actually help.
class FailureView extends StatelessWidget {
  const FailureView({
    super.key,
    required this.failure,
    this.onRetry,
    this.onSignIn,
    this.onOpenSettings,
  });

  final AppFailure failure;
  final VoidCallback? onRetry;
  final VoidCallback? onSignIn;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final palette = NvPalette.of(context);
    final text = Theme.of(context).textTheme;
    final action = switch (failure.kind) {
      FailureKind.unauthorized => onSignIn == null
          ? null
          : FilledButton(onPressed: onSignIn, child: const Text('Sign in')),
      FailureKind.permission => onOpenSettings == null
          ? null
          : FilledButton(onPressed: onOpenSettings, child: const Text('Open settings')),
      _ => onRetry == null ? null : FilledButton(onPressed: onRetry, child: const Text('Try again')),
    };
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              NvGlow(
                size: 140,
                opacity: 0.5,
                child: Icon(Icons.error_outline_rounded, size: 34, color: palette.danger),
              ),
              const SizedBox(height: 8),
              Text(
                failure.message,
                style: text.bodyLarge?.copyWith(color: palette.ink),
                textAlign: TextAlign.center,
              ),
              if (action != null) ...<Widget>[const SizedBox(height: 24), action],
            ],
          ),
        ),
      ),
    );
  }
}

/// A one-line banner for a failure that should not replace the screen.
class FailureBanner extends StatelessWidget {
  const FailureBanner({super.key, required this.failure, this.onDismiss});

  final AppFailure failure;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final palette = NvPalette.of(context);
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      decoration: BoxDecoration(
        color: palette.danger.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: palette.danger.withValues(alpha: 0.26)),
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.warning_amber_rounded, color: palette.danger, size: 19),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              failure.message,
              style: text.bodySmall?.copyWith(color: palette.danger, fontSize: 13, height: 1.35),
            ),
          ),
          if (onDismiss != null)
            IconButton(
              onPressed: onDismiss,
              icon: const Icon(Icons.close_rounded, size: 18),
              tooltip: 'Dismiss',
              color: palette.danger,
            ),
        ],
      ),
    );
  }
}
