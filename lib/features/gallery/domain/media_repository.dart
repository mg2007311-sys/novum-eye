import 'dart:io';

import '../../device/domain/device_models.dart';
import 'media_models.dart';

/// The gallery's storage contract.
///
/// Everything the app saves passes through here, which is where file names are
/// sanitised and where a path can never escape the app's own directory.
abstract class MediaRepository {
  Future<List<MediaItem>> load();

  Future<MediaItem> save(MediaTransfer transfer);

  Future<void> delete(String id);

  Future<void> clearAll();

  /// The file behind an item, checked to be inside the media directory.
  Future<File> fileFor(MediaItem item);
}
