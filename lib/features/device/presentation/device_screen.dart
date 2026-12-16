import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/theme.dart';
import '../../../shared/responsive/breakpoints.dart';
import '../../../shared/widgets/nv.dart';
import '../../../shared/widgets/status_views.dart';
import '../domain/device_models.dart';
import 'device_controller.dart';

/// Connect to the glasses, watch their telemetry, change zoom and capture.
///
/// One screen, three states: nothing paired, searching, connected. Each state
/// offers one obvious action, and the same widget tree serves a phone, a tablet
/// and a desktop.
class DeviceScreen extends ConsumerWidget {
  const DeviceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(deviceControllerProvider);
    final controller = ref.read(deviceControllerProvider.notifier);
    final window = Breakpoints.of(context);
    final palette = NvPalette.of(context);
    final text = Theme.of(context).textTheme;

    final pairing = <Widget>[
      if (state.failure != null)
        FailureBanner(
          failure: state.failure!,
          onDismiss: controller.dismissFailure,
        ),
      FilledButton.icon(
        onPressed: state.isScanning ? null : controller.scan,
        icon: state.isScanning
            ? const SizedBox(
                width: 17,
                height: 17,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
              )
            : const Icon(Icons.bluetooth_searching_rounded, size: 20),
        label: Text(state.isScanning ? 'Searching...' : 'Search nearby'),
      ),
      Text(
        'Turn the glasses on and keep them within a metre of this device.',
        textAlign: TextAlign.center,
        style: text.bodySmall?.copyWith(color: palette.inkMuted),
      ),
      if (state.devices.isNotEmpty)
        NvSection(
          label: 'Found nearby',
          children: <Widget>[
            for (final device in state.devices)
              NvRow(
                leading: Icon(Icons.visibility_outlined, size: 20, color: palette.accent),
                title: device.name,
                subtitle: 'Signal ${device.rssi} dBm',
                trailing: FilledButton(
                  onPressed: () => controller.connect(device),
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                  child: const Text('Connect'),
                ),
              ),
          ],
        ),
    ];

    final connected = <Widget>[
      if (state.failure != null)
        FailureBanner(
          failure: state.failure!,
          onDismiss: controller.dismissFailure,
        ),
      _StatusCard(status: state.status),
      _ZoomSection(status: state.status, controller: controller),
      _CaptureSection(state: state, controller: controller),
      if (state.lastFrame != null) _LastFrameCard(frame: state.lastFrame!),
    ];

    final children = <Widget>[
      NvAppear(child: _Hero(state: state, controller: controller)),
      const SizedBox(height: 28),
      if (window == WindowClass.expanded && state.isConnected)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(child: _Stack(children: connected.take(2).toList())),
            const SizedBox(width: 28),
            Expanded(child: _Stack(children: connected.skip(2).toList())),
          ],
        )
      else
        _Stack(children: state.isConnected ? connected : pairing),
    ];

    final horizontal = window == WindowClass.compact ? 20.0 : 40.0;
    final maxWidth = window == WindowClass.expanded ? Breakpoints.maxContentWidth : 560.0;
    final content = Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );

    if (state.isConnected) {
      return ListView(
        padding: EdgeInsets.fromLTRB(horizontal, 24, horizontal, 48),
        children: <Widget>[content],
      );
    }

    // Nothing paired yet: the page asks for one decision, so it sits in the
    // middle of the window the way a pairing sheet does, and still scrolls.
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(horizontal, 24, horizontal, 40),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight - 64),
          child: Center(child: content),
        ),
      ),
    );
  }
}

/// A vertical stack with even air between its parts.
class _Stack extends StatelessWidget {
  const _Stack({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final out = <Widget>[];
    for (var index = 0; index < children.length; index++) {
      out.add(NvAppear(index: index + 1, child: children[index]));
      if (index < children.length - 1) {
        out.add(const SizedBox(height: 18));
      }
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: out);
  }
}

/// The top of the page: the mark, the name, and where the connection stands.
class _Hero extends StatelessWidget {
  const _Hero({required this.state, required this.controller});

  final DeviceState state;
  final DeviceController controller;

  @override
  Widget build(BuildContext context) {
    final palette = NvPalette.of(context);
    final text = Theme.of(context).textTheme;
    final (label, color) = switch (state.connection) {
      GlassesConnectionState.connected => ('Connected', palette.accent),
      GlassesConnectionState.connecting => ('Connecting', palette.accent),
      GlassesConnectionState.reconnecting => ('Reconnecting', palette.accent),
      GlassesConnectionState.scanning => ('Searching', palette.accent),
      GlassesConnectionState.failed => ('Connection failed', palette.danger),
      GlassesConnectionState.idle => ('Not connected', palette.inkMuted),
    };
    // The transport names the simulator "Novum Eye (simulator)"; the chip below
    // already says so, and the name reads better on its own.
    final rawName = state.connectedDevice?.name ?? 'Novum Eye';
    final name = rawName.replaceAll(RegExp(r'\s*\(simulator\)', caseSensitive: false), '');
    final simulated = state.connectedDevice?.isSimulated ?? false;
    final connected = state.isConnected;

    return Column(
      children: <Widget>[
        NvGlow(
          size: connected ? 168 : 236,
          opacity: connected ? 0.7 : 1,
          child: AnimatedScale(
            scale: connected ? 0.78 : 1,
            duration: const Duration(milliseconds: 420),
            curve: Curves.easeOutCubic,
            child: NvLogo(width: connected ? 165 : 200),
          ),
        ),
        Text(
          name,
          textAlign: TextAlign.center,
          style: connected ? text.headlineMedium : text.displayMedium,
        ),
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            NvStatusPill(label: label, color: color),
            if (connected && simulated)
              NvChip('Simulator', onDark: false, icon: Icons.science_outlined),
          ],
        ),
        if (!connected) ...<Widget>[
          const SizedBox(height: 10),
          Text(
            'Pair Novum Eye, check the battery and frame a shot.',
            textAlign: TextAlign.center,
            style: text.bodyMedium?.copyWith(color: palette.inkMuted),
          ),
        ] else ...<Widget>[
          const SizedBox(height: 4),
          TextButton(
            onPressed: controller.disconnect,
            style: TextButton.styleFrom(
              foregroundColor: palette.inkMuted,
              minimumSize: const Size(0, 40),
            ),
            child: const Text('Disconnect'),
          ),
        ],
      ],
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.status});

  final GlassesStatus? status;

  @override
  Widget build(BuildContext context) {
    final palette = NvPalette.of(context);
    final text = Theme.of(context).textTheme;
    final current = status;
    if (current == null) {
      return NvSurface(
        child: Row(
          children: <Widget>[
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 14),
            Text('Reading the glasses...', style: text.bodyMedium?.copyWith(color: palette.inkMuted)),
          ],
        ),
      );
    }
    return NvSurface(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          NvBatteryRing(percent: current.batteryPercent, charging: current.charging),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _Metric(label: 'Firmware', value: current.firmwareVersion),
                const SizedBox(height: 10),
                _Metric(label: 'Signal', value: '${current.signalStrength}'),
                const SizedBox(height: 10),
                _Metric(
                  label: 'Updated',
                  value: DateFormat.Hm().format(current.updatedAt.toLocal()),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final palette = NvPalette.of(context);
    final text = Theme.of(context).textTheme;
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            label,
            style: text.bodySmall?.copyWith(color: palette.inkMuted),
          ),
        ),
        Text(value, style: text.titleSmall?.copyWith(fontSize: 14)),
      ],
    );
  }
}

class _ZoomSection extends StatelessWidget {
  const _ZoomSection({required this.status, required this.controller});

  final GlassesStatus? status;
  final DeviceController controller;

  @override
  Widget build(BuildContext context) {
    final palette = NvPalette.of(context);
    final text = Theme.of(context).textTheme;
    final current = status?.zoom ?? ZoomLevel.x1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        NvSectionLabel('Zoom', trailing: Text('Optical', style: text.bodySmall?.copyWith(color: palette.inkMuted))),
        NvSegmented<ZoomLevel>(
          value: current,
          onChanged: controller.setZoom,
          segments: <NvSegment<ZoomLevel>>[
            for (final level in ZoomLevel.values)
              NvSegment<ZoomLevel>(value: level, label: level.label),
          ],
        ),
      ],
    );
  }
}

class _CaptureSection extends StatelessWidget {
  const _CaptureSection({required this.state, required this.controller});

  final DeviceState state;
  final DeviceController controller;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const NvSectionLabel('Capture'),
        FilledButton.icon(
          onPressed: state.isCapturing ? null : controller.captureFrame,
          icon: state.isCapturing
              ? const SizedBox(
                  width: 17,
                  height: 17,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : const Icon(Icons.camera_alt_outlined, size: 20),
          label: const Text('Take a photo'),
        ),
        const SizedBox(height: 10),
        Row(
          children: <Widget>[
            Expanded(
              child: OutlinedButton.icon(
                onPressed: state.isFetchingMedia ? null : () => controller.fetchLatestMedia(),
                icon: const Icon(Icons.download_outlined, size: 18),
                label: const Text('Last photo'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: state.isFetchingMedia ? null : () => controller.fetchLatestMedia(video: true),
                icon: const Icon(Icons.movie_outlined, size: 18),
                label: const Text('Last video'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _LastFrameCard extends StatelessWidget {
  const _LastFrameCard({required this.frame});

  final CapturedFrame frame;

  @override
  Widget build(BuildContext context) {
    final palette = NvPalette.of(context);
    final text = Theme.of(context).textTheme;
    return NvSurface(
      padding: EdgeInsets.zero,
      clip: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AspectRatio(
            aspectRatio: 4 / 3,
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                Image.memory(
                  frame.bytes,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  errorBuilder: (context, error, stackTrace) => ColoredBox(
                    color: palette.surfaceRaised,
                    child: Center(
                      child: Text(
                        'This frame could not be displayed.',
                        style: text.bodyMedium?.copyWith(color: palette.inkMuted),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 12,
                  top: 12,
                  child: NvChip(frame.zoom.label, icon: Icons.zoom_in_rounded),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'Last frame · ${frame.zoom.label} · ${DateFormat.Hm().format(frame.capturedAt.toLocal())}',
                    style: text.bodySmall?.copyWith(color: palette.ink),
                  ),
                ),
                Text(
                  '${(frame.bytes.lengthInBytes / 1024).round()} KB',
                  style: text.bodySmall?.copyWith(color: palette.inkMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
