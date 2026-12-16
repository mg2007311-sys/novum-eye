import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/errors/app_failure.dart';
import '../../../shared/responsive/breakpoints.dart';
import '../../../shared/widgets/nv.dart';
import '../../../shared/widgets/status_views.dart';
import '../domain/media_models.dart';
import 'gallery_controller.dart';
import 'media_preview_screen.dart';

/// Everything the glasses have sent, newest first.
///
/// The grid is the same widget on every device; only the column count changes,
/// which keeps one photo one tap away on a phone and four across on a laptop.
class GalleryScreen extends ConsumerWidget {
  const GalleryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final media = ref.watch(galleryControllerProvider);
    final controller = ref.read(galleryControllerProvider.notifier);
    final palette = NvPalette.of(context);
    final window = Breakpoints.of(context);
    final columns = switch (window) {
      WindowClass.compact => 2,
      WindowClass.medium => 3,
      WindowClass.expanded => 4,
    };

    return media.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stackTrace) => FailureView(
        failure: error is AppFailure ? error : AppFailure.fromException(error),
        onRetry: controller.refresh,
      ),
      data: (items) => RefreshIndicator(
        onRefresh: controller.refresh,
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            window == WindowClass.compact ? 20 : 40,
            28,
            window == WindowClass.compact ? 20 : 40,
            48,
          ),
          children: <Widget>[
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: Breakpoints.maxContentWidth),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    NvAppear(
                      child: NvScreenHeader(
                        title: 'Gallery',
                        subtitle: items.isEmpty
                            ? 'Photos and videos from the glasses land here.'
                            : '${items.length} item${items.length == 1 ? '' : 's'} on this device.',
                        trailing: items.isEmpty
                            ? null
                            : TextButton(
                                onPressed: () => _confirmClear(context, controller),
                                style: TextButton.styleFrom(foregroundColor: palette.inkMuted),
                                child: const Text('Clear'),
                              ),
                      ),
                    ),
                    const SizedBox(height: 26),
                    if (items.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(top: 24),
                        child: EmptyView(
                          icon: Icons.photo_library_outlined,
                          title: 'No photos yet',
                          message: 'Connect the glasses, take a photo on the Glasses screen, and it will appear here.',
                        ),
                      )
                    else
                      NvAppear(
                        index: 1,
                        child: GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: items.length,
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: columns,
                            mainAxisSpacing: 12,
                            crossAxisSpacing: 12,
                            childAspectRatio: 1,
                          ),
                          itemBuilder: (context, index) => _MediaTile(item: items[index]),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmClear(BuildContext context, GalleryController controller) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete every photo and video?'),
        content: const Text('This removes the files from this device. Anything already shared stays where you sent it.'),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Delete all')),
        ],
      ),
    );
    if (confirmed ?? false) {
      await controller.clearAll();
    }
  }
}

class _MediaTile extends StatelessWidget {
  const _MediaTile({required this.item});

  final MediaItem item;

  @override
  Widget build(BuildContext context) {
    final palette = NvPalette.of(context);
    return NvPressable(
      radius: 22,
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => MediaPreviewScreen(item: item)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: DecoratedBox(
          decoration: BoxDecoration(border: Border.all(color: palette.hairline)),
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              if (item.isVideo)
                ColoredBox(
                  color: palette.surfaceRaised,
                  child: Center(
                    child: Icon(Icons.play_circle_outline, size: 40, color: palette.inkMuted),
                  ),
                )
              else
                Image.file(
                  File(item.localPath),
                  fit: BoxFit.cover,
                  cacheWidth: 600,
                  errorBuilder: (context, error, stackTrace) => ColoredBox(
                    color: palette.surfaceRaised,
                    child: Center(
                      child: Icon(Icons.broken_image_outlined, color: palette.inkMuted),
                    ),
                  ),
                ),
              Positioned(
                left: 8,
                right: 8,
                bottom: 8,
                child: Row(
                  children: <Widget>[
                    if (item.zoom != null) NvChip(item.zoom!.label),
                    const Spacer(),
                    NvChip(DateFormat.Md().format(item.capturedAt.toLocal())),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
