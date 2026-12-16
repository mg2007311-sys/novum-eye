import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';

import '../../../core/errors/app_failure.dart';
import '../domain/media_models.dart';
import 'gallery_controller.dart';

/// One photo or video, full screen, with the two actions that matter: share it
/// or delete it from this device.
class MediaPreviewScreen extends ConsumerStatefulWidget {
  const MediaPreviewScreen({super.key, required this.item});

  final MediaItem item;

  @override
  ConsumerState<MediaPreviewScreen> createState() => _MediaPreviewScreenState();
}

class _MediaPreviewScreenState extends ConsumerState<MediaPreviewScreen> {
  VideoPlayerController? _video;
  bool _preparing = false;
  String? _videoProblem;

  @override
  void initState() {
    super.initState();
    if (widget.item.isVideo) {
      unawaited(_prepareVideo());
    }
  }

  Future<void> _prepareVideo() async {
    final controller = VideoPlayerController.file(File(widget.item.localPath));
    _video = controller;
    setState(() => _preparing = true);
    try {
      await controller.initialize();
      await controller.setLooping(true);
      await controller.play();
    } on Object {
      setState(() => _videoProblem = 'This video could not be played on this device. You can still share or delete it.');
    } finally {
      if (mounted) {
        setState(() => _preparing = false);
      }
    }
  }

  @override
  void dispose() {
    unawaited(_video?.dispose());
    super.dispose();
  }

  Future<void> _share() async {
    try {
      final file = await ref.read(mediaRepositoryProvider).fileFor(widget.item);
      await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[XFile(file.path, mimeType: widget.item.mimeType)],
          subject: 'Photo from Novum Eye',
        ),
      );
    } on AppFailure catch (failure) {
      _showMessage(failure.message);
    } on Object {
      _showMessage('This item could not be shared.');
    }
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this item?'),
        content: const Text('It is removed from this device only.'),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Delete')),
        ],
      ),
    );
    if (!(confirmed ?? false) || !mounted) {
      return;
    }
    await ref.read(galleryControllerProvider.notifier).delete(widget.item.id);
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final item = widget.item;
    final video = _video;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${item.zoom?.label ?? 'Photo'} · ${DateFormat.yMMMd().add_Hm().format(item.capturedAt.toLocal())}',
        ),
        actions: <Widget>[
          IconButton(onPressed: _share, icon: const Icon(Icons.ios_share), tooltip: 'Share'),
          IconButton(onPressed: _delete, icon: const Icon(Icons.delete_outline), tooltip: 'Delete'),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Expanded(
              child: ColoredBox(
                color: Colors.black,
                child: Center(
                  child: item.isVideo
                      ? _buildVideo(video, theme)
                      : InteractiveViewer(
                          maxScale: 5,
                          child: Image.file(
                            File(item.localPath),
                            fit: BoxFit.contain,
                            errorBuilder: (context, error, stackTrace) => Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                'This photo could not be opened.',
                                style: theme.textTheme.bodyLarge?.copyWith(color: Colors.white),
                              ),
                            ),
                          ),
                        ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      '${item.kind == MediaKind.video ? 'Video' : 'Photo'} · ${item.sizeLabel} · ${item.source}',
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ),
                  if (video != null && video.value.isInitialized)
                    IconButton(
                      onPressed: () => setState(() {
                        if (video.value.isPlaying) {
                          video.pause();
                        } else {
                          video.play();
                        }
                      }),
                      icon: Icon(video.value.isPlaying ? Icons.pause : Icons.play_arrow),
                      tooltip: video.value.isPlaying ? 'Pause' : 'Play',
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVideo(VideoPlayerController? video, ThemeData theme) {
    if (_videoProblem != null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          _videoProblem!,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge?.copyWith(color: Colors.white),
        ),
      );
    }
    if (_preparing || video == null || !video.value.isInitialized) {
      return const CircularProgressIndicator();
    }
    return AspectRatio(
      aspectRatio: video.value.aspectRatio,
      child: VideoPlayer(video),
    );
  }
}
