import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/providers.dart';
import '../../../shared/responsive/breakpoints.dart';
import '../../../shared/widgets/nv.dart';
import '../../../shared/widgets/status_views.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../device/domain/device_models.dart';
import '../../gallery/presentation/gallery_controller.dart';
import '../../usage/presentation/usage_providers.dart';
import '../domain/user_settings.dart';
import 'settings_controller.dart';

/// Account, assistant behaviour, privacy and usage, in one place.
///
/// Grouped the way iOS groups settings: a label, a rounded block of rows, and
/// hairlines between them. Every row says what it does without a legend.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsControllerProvider);
    final user = ref.watch(authControllerProvider).value;
    final config = ref.watch(appConfigProvider);
    final palette = NvPalette.of(context);
    final text = Theme.of(context).textTheme;
    final window = Breakpoints.of(context);

    return settings.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stackTrace) => FailureView(
        failure: error is AppFailure ? error : AppFailure.fromException(error),
        onRetry: () => ref.invalidate(settingsControllerProvider),
      ),
      data: (current) => ListView(
        padding: EdgeInsets.fromLTRB(
          window == WindowClass.compact ? 20 : 40,
          28,
          window == WindowClass.compact ? 20 : 40,
          48,
        ),
        children: <Widget>[
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  NvAppear(child: const NvScreenHeader(title: 'Settings')),
                  const SizedBox(height: 26),
                  NvAppear(
                    index: 1,
                    child: NvSection(
                      label: 'Account',
                      children: <Widget>[
                        NvRow(
                          leading: _Avatar(
                            label: (user?.displayName ?? 'N').substring(0, 1).toUpperCase(),
                          ),
                          title: user?.displayName ?? 'Not signed in',
                          subtitle: user?.email ?? '',
                        ),
                        NvRow(
                          title: 'Sign out',
                          onTap: () => ref.read(authControllerProvider.notifier).signOut(),
                        ),
                        NvRow(
                          title: 'Delete account',
                          destructive: true,
                          onTap: () => _confirmDeleteAccount(context, ref),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  NvAppear(
                    index: 2,
                    child: NvSection(
                      label: 'Assistant',
                      children: <Widget>[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              Text('Default zoom', style: text.titleSmall?.copyWith(fontSize: 15.5)),
                              const SizedBox(height: 10),
                              NvSegmented<ZoomLevel>(
                                value: current.defaultZoom,
                                onChanged: (level) => ref.read(settingsControllerProvider.notifier).change(
                                      (value) => value.copyWith(defaultZoom: level),
                                    ),
                                segments: <NvSegment<ZoomLevel>>[
                                  for (final level in ZoomLevel.values)
                                    NvSegment<ZoomLevel>(value: level, label: level.label),
                                ],
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              Text('Voice comes from', style: text.titleSmall?.copyWith(fontSize: 15.5)),
                              const SizedBox(height: 10),
                              NvSegmented<AudioOutput>(
                                value: current.audioOutput,
                                onChanged: (output) => ref.read(settingsControllerProvider.notifier).change(
                                      (value) => value.copyWith(audioOutput: output),
                                    ),
                                segments: const <NvSegment<AudioOutput>>[
                                  NvSegment<AudioOutput>(
                                    value: AudioOutput.phone,
                                    label: 'Phone',
                                    icon: Icons.smartphone_rounded,
                                  ),
                                  NvSegment<AudioOutput>(
                                    value: AudioOutput.glasses,
                                    label: 'Glasses',
                                    icon: Icons.visibility_outlined,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  NvAppear(
                    index: 3,
                    child: NvSection(
                      label: 'Privacy',
                      children: <Widget>[
                        _SwitchRow(
                          title: 'Save photos automatically',
                          subtitle: 'Photos and videos from the glasses are kept on this device.',
                          value: current.saveMediaAutomatically,
                          onChanged: (value) => ref.read(settingsControllerProvider.notifier).change(
                                (settings) => settings.copyWith(saveMediaAutomatically: value),
                              ),
                        ),
                        _SwitchRow(
                          title: 'Share crash reports',
                          subtitle: 'Off by default. No photos, audio or questions are ever included.',
                          value: current.shareDiagnostics,
                          onChanged: (value) => ref.read(settingsControllerProvider.notifier).change(
                                (settings) => settings.copyWith(shareDiagnostics: value),
                              ),
                        ),
                        NvRow(
                          leading: Icon(Icons.delete_sweep_outlined, size: 20, color: palette.danger),
                          title: 'Delete all media on this device',
                          destructive: true,
                          onTap: () => _confirmClearMedia(context, ref),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  NvAppear(
                    index: 4,
                    child: NvSection(
                      label: 'Usage',
                      children: <Widget>[
                        ref.watch(usageProvider).when(
                              loading: () => const Padding(
                                padding: EdgeInsets.symmetric(vertical: 18, horizontal: 18),
                                child: LinearProgressIndicator(minHeight: 3),
                              ),
                              error: (error, stackTrace) => Padding(
                                padding: const EdgeInsets.all(18),
                                child: Text(
                                  error is AppFailure ? error.message : 'Usage could not be loaded.',
                                  style: text.bodyMedium?.copyWith(color: palette.inkMuted),
                                ),
                              ),
                              data: (usage) => usage == null
                                  ? Padding(
                                      padding: const EdgeInsets.all(18),
                                      child: Text(
                                        'Usage appears here once the Novum backend is connected. This build is running in demo mode.',
                                        style: text.bodyMedium?.copyWith(color: palette.inkMuted),
                                      ),
                                    )
                                  : Column(
                                      children: <Widget>[
                                        _ValueRow(label: 'Questions', value: '${usage.requests}'),
                                        _ValueRow(label: 'Voice', value: usage.audioLabel),
                                        _ValueRow(label: 'Photos sent', value: '${usage.imageCount}'),
                                        _ValueRow(
                                          label: 'Estimated cost',
                                          value: usage.costLabel,
                                          emphasised: true,
                                        ),
                                      ],
                                    ),
                            ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  NvAppear(
                    index: 5,
                    child: NvSection(
                      label: 'About',
                      children: <Widget>[
                        _ValueRow(label: 'App', value: config.appName),
                        _ValueRow(label: 'Version', value: '1.0.0 (1)'),
                        _ValueRow(label: 'Environment', value: config.environment.name),
                        _ValueRow(label: 'Glasses', value: config.useMockGlasses ? 'Simulator' : 'Bluetooth'),
                        _ValueRow(
                          label: 'Backend',
                          value: config.useMockBackend ? 'Demo mode' : config.apiBaseUrl,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDeleteAccount(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete your account?'),
        content: const Text(
          'This removes your account on the Novum backend and signs you out here. Photos on this device are not touched.',
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Delete account')),
        ],
      ),
    );
    if (!(confirmed ?? false)) {
      return;
    }
    final success = await ref.read(authControllerProvider.notifier).deleteAccount();
    if (!success && context.mounted) {
      final failure = ref.read(authControllerProvider).error;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            failure is AppFailure ? failure.message : 'The account could not be deleted. Try again.',
          ),
        ),
      );
    }
  }

  Future<void> _confirmClearMedia(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete every photo and video?'),
        content: const Text('This removes the files from this device only.'),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Delete all')),
        ],
      ),
    );
    if (confirmed ?? false) {
      await ref.read(galleryControllerProvider.notifier).clearAll();
    }
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = NvPalette.of(context);
    return Container(
      width: 42,
      height: 42,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: palette.accentSoft,
        border: Border.all(color: palette.accent.withValues(alpha: 0.28)),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(color: palette.accent),
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = NvPalette.of(context);
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 15, 14, 15),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(title, style: text.titleSmall?.copyWith(fontSize: 15.5)),
                const SizedBox(height: 3),
                Text(subtitle, style: text.bodySmall?.copyWith(color: palette.inkMuted)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Switch.adaptive(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _ValueRow extends StatelessWidget {
  const _ValueRow({required this.label, required this.value, this.emphasised = false});

  final String label;
  final String value;
  final bool emphasised;

  @override
  Widget build(BuildContext context) {
    final palette = NvPalette.of(context);
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: text.bodyMedium?.copyWith(color: palette.inkMuted),
            ),
          ),
          const SizedBox(width: 16),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: text.bodyMedium?.copyWith(
                fontWeight: emphasised ? FontWeight.w600 : FontWeight.w400,
                color: emphasised ? palette.accent : palette.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
