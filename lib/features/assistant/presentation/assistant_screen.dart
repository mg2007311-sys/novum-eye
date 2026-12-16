import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../shared/responsive/breakpoints.dart';
import '../../../shared/widgets/nv.dart';
import '../../../shared/widgets/status_views.dart';
import '../../device/presentation/device_controller.dart';
import '../domain/assistant_models.dart';
import 'assistant_controller.dart';

/// Talk to the assistant.
///
/// One turn is: speak, look, answer, hear. The screen shows each stage so a
/// person always knows whether the app is listening, thinking or talking, and
/// the microphone is a single, large target on every device.
class AssistantScreen extends ConsumerWidget {
  const AssistantScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(assistantControllerProvider);
    final controller = ref.read(assistantControllerProvider.notifier);
    final device = ref.watch(deviceControllerProvider);
    final window = Breakpoints.of(context);

    final controls = <Widget>[
      if (state.failure != null)
        FailureBanner(failure: state.failure!, onDismiss: controller.dismissFailure),
      _MicrophoneCard(
        state: state,
        onStart: controller.startListening,
        onStop: controller.stopAndAsk,
        onCancel: controller.cancel,
        connected: device.isConnected,
      ),
      _ContextCard(
        state: state,
        hasFrame: device.lastFrame != null,
        frameBytes: device.lastFrame?.bytes,
        zoomLabel: device.status?.zoom.label,
        onToggleFrame: (value) => controller.setAttachFrame(value: value),
        onSourceChanged: controller.setSource,
      ),
    ];

    final conversation = <Widget>[
      _TranscriptCard(state: state, onReplay: controller.replay),
    ];

    final body = window == WindowClass.expanded
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(child: _Stack(children: controls)),
              const SizedBox(width: 28),
              Expanded(child: _Stack(children: conversation)),
            ],
          )
        : _Stack(children: <Widget>[...controls, ...conversation]);

    return ListView(
      padding: EdgeInsets.fromLTRB(
        window == WindowClass.compact ? 20 : 40,
        28,
        window == WindowClass.compact ? 20 : 40,
        48,
      ),
      children: <Widget>[
        Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: window == WindowClass.expanded ? Breakpoints.maxContentWidth : 560,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                NvAppear(
                  child: const NvScreenHeader(
                    title: 'Assistant',
                    subtitle: 'Ask about what the glasses see. Answers are kept short so they are easy to listen to.',
                  ),
                ),
                const SizedBox(height: 24),
                body,
              ],
            ),
          ),
        ),
      ],
    );
  }
}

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

/// The microphone, the stage, and the one thing to do next.
class _MicrophoneCard extends StatelessWidget {
  const _MicrophoneCard({
    required this.state,
    required this.onStart,
    required this.onStop,
    required this.onCancel,
    required this.connected,
  });

  final AssistantState state;
  final Future<void> Function() onStart;
  final Future<void> Function() onStop;
  final Future<void> Function() onCancel;
  final bool connected;

  @override
  Widget build(BuildContext context) {
    final palette = NvPalette.of(context);
    final text = Theme.of(context).textTheme;
    final recording = state.isRecording;
    final busy = state.isWorking;
    final tint = recording ? palette.danger : palette.accent;

    return NvSurface(
      padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 20),
      child: Column(
        children: <Widget>[
          Text(
            state.stageLabel,
            textAlign: TextAlign.center,
            style: text.headlineSmall,
          ),
          const SizedBox(height: 8),
          Text(
            recording
                ? '${state.recordedSeconds.toStringAsFixed(1)}s · tap to stop and ask'
                : busy
                    ? 'Working on your question'
                    : 'Tap the microphone and ask a question',
            textAlign: TextAlign.center,
            style: text.bodySmall?.copyWith(color: palette.inkMuted),
          ),
          const SizedBox(height: 26),
          Semantics(
            button: true,
            label: recording ? 'Stop and ask' : 'Start listening',
            child: NvGlow(
              size: 196,
              opacity: recording ? 1 : 0.6,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: busy
                    ? null
                    : () {
                        if (recording) {
                          onStop();
                        } else {
                          onStart();
                        }
                      },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  width: 104,
                  height: 104,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: recording
                          ? <Color>[palette.danger, palette.danger.withValues(alpha: 0.82)]
                          : <Color>[palette.accent, palette.accent.withValues(alpha: 0.78)],
                    ),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: tint.withValues(alpha: 0.34),
                        blurRadius: 26,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: Icon(
                    recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                    size: 42,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
          if (busy) ...<Widget>[
            const SizedBox(height: 22),
            SizedBox(
              width: 120,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: const LinearProgressIndicator(minHeight: 3),
              ),
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: onCancel,
              style: TextButton.styleFrom(foregroundColor: palette.inkMuted),
              child: const Text('Cancel'),
            ),
          ],
          if (recording && state.source == AudioSource.glasses && !connected) ...<Widget>[
            const SizedBox(height: 18),
            Text(
              'The glasses are not connected, so the phone microphone will be used.',
              textAlign: TextAlign.center,
              style: text.bodySmall?.copyWith(color: palette.danger),
            ),
          ],
        ],
      ),
    );
  }
}

class _ContextCard extends StatelessWidget {
  const _ContextCard({
    required this.state,
    required this.hasFrame,
    required this.frameBytes,
    required this.zoomLabel,
    required this.onToggleFrame,
    required this.onSourceChanged,
  });

  final AssistantState state;
  final bool hasFrame;
  final List<int>? frameBytes;
  final String? zoomLabel;
  final ValueChanged<bool> onToggleFrame;
  final ValueChanged<AudioSource> onSourceChanged;

  @override
  Widget build(BuildContext context) {
    final palette = NvPalette.of(context);
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const NvSectionLabel('What the assistant gets'),
        NvSurface(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 12, 8),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text('Attach the last photo', style: text.titleSmall?.copyWith(fontSize: 15.5)),
                          const SizedBox(height: 3),
                          Text(
                            hasFrame
                                ? 'The frame from the glasses goes with your question${zoomLabel == null ? '' : ' at $zoomLabel'}.'
                                : 'No photo yet. Take one on the Glasses screen and it will be attached.',
                            style: text.bodySmall?.copyWith(color: palette.inkMuted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Switch.adaptive(
                      value: state.attachFrame,
                      onChanged: onToggleFrame,
                    ),
                  ],
                ),
              ),
              if (hasFrame && frameBytes != null && state.attachFrame) ...<Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: AspectRatio(
                      aspectRatio: 16 / 9,
                      child: Stack(
                        fit: StackFit.expand,
                        children: <Widget>[
                          Image.memory(
                            Uint8List.fromList(frameBytes!),
                            fit: BoxFit.cover,
                            gaplessPlayback: true,
                          ),
                          if (zoomLabel != null)
                            Positioned(
                              left: 10,
                              top: 10,
                              child: NvChip(zoomLabel!, icon: Icons.zoom_in_rounded),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
              Padding(
                padding: const EdgeInsets.only(left: 18),
                child: Divider(height: 1, thickness: 1, color: palette.hairline),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text('Voice from', style: text.labelLarge?.copyWith(color: palette.inkMuted)),
                    const SizedBox(height: 10),
                    NvSegmented<AudioSource>(
                      value: state.source,
                      onChanged: onSourceChanged,
                      segments: const <NvSegment<AudioSource>>[
                        NvSegment<AudioSource>(
                          value: AudioSource.phone,
                          label: 'Phone',
                          icon: Icons.smartphone_rounded,
                        ),
                        NvSegment<AudioSource>(
                          value: AudioSource.glasses,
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
      ],
    );
  }
}

class _TranscriptCard extends StatelessWidget {
  const _TranscriptCard({required this.state, required this.onReplay});

  final AssistantState state;
  final Future<void> Function() onReplay;

  @override
  Widget build(BuildContext context) {
    final palette = NvPalette.of(context);
    final text = Theme.of(context).textTheme;
    final hasAnything = state.transcript.isNotEmpty || state.answer.isNotEmpty;

    if (!hasAnything) {
      return NvSurface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('Conversation', style: text.labelLarge?.copyWith(color: palette.inkMuted)),
            const SizedBox(height: 10),
            Text(
              'Your question and the answer appear here.',
              style: text.bodyMedium?.copyWith(color: palette.inkMuted),
            ),
          ],
        ),
      );
    }

    return NvSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (state.transcript.isNotEmpty) ...<Widget>[
            Text('You asked', style: text.labelSmall?.copyWith(color: palette.inkMuted, letterSpacing: 0.8)),
            const SizedBox(height: 6),
            Text(state.transcript, style: text.bodyLarge),
            const SizedBox(height: 18),
          ],
          Text('Answer', style: text.labelSmall?.copyWith(color: palette.inkMuted, letterSpacing: 0.8)),
          const SizedBox(height: 6),
          SelectableText(
            state.answer.isEmpty ? '...' : state.answer,
            style: text.headlineSmall?.copyWith(fontSize: 20, height: 1.35, fontWeight: FontWeight.w500),
          ),
          if (state.lastTurn != null) ...<Widget>[
            const SizedBox(height: 14),
            Text(
              'Answered in ${state.lastTurn!.latency.inMilliseconds} ms'
              '${state.lastTurn!.usedImage ? ' with a photo' : ''}',
              style: text.bodySmall?.copyWith(color: palette.inkMuted),
            ),
          ],
          if (state.hasReplay) ...<Widget>[
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: onReplay,
              icon: const Icon(Icons.replay_rounded, size: 18),
              label: const Text('Play the answer again'),
            ),
          ],
        ],
      ),
    );
  }
}
