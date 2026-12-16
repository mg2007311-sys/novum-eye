import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/utils/ids.dart';
import '../../../core/utils/path_safety.dart';
import '../../device/domain/device_models.dart';
import '../domain/media_models.dart';
import '../domain/media_repository.dart';

typedef DirectoryResolver = Future<Directory> Function();

/// Keeps media as plain files plus one JSON index.
///
/// Files are named by the app, never by the sender, and every path is resolved
/// inside the media directory. The index is written to a temporary file and
/// renamed, so a crash mid-write cannot leave a half-written index behind.
class FileMediaStore implements MediaRepository {
  FileMediaStore({
    DirectoryResolver? rootDirectory,
    IdGenerator? idGenerator,
    AppLogger? logger,
  })  : _rootDirectory = rootDirectory ?? _defaultRoot,
        _idGenerator = idGenerator ?? IdGenerator(),
        _logger = logger ?? AppLogger.instance;

  static const String indexFileName = 'index.json';

  final DirectoryResolver _rootDirectory;
  final IdGenerator _idGenerator;
  final AppLogger _logger;

  Directory? _root;

  static Future<Directory> _defaultRoot() async {
    // A browser has no documents directory. Saying so beats a gallery that
    // spins forever: the files are a device feature, not a web one.
    if (kIsWeb) {
      throw const AppFailure(
        kind: FailureKind.storage,
        message: 'Photos stay on the device, so the gallery has nothing to show in the browser build.',
      );
    }
    final documents = await getApplicationDocumentsDirectory();
    return Directory('${documents.path}/media');
  }

  Future<Directory> _ensureRoot() async {
    final existing = _root;
    if (existing != null) {
      return existing;
    }
    final directory = await _rootDirectory();
    if (!directory.existsSync()) {
      await directory.create(recursive: true);
    }
    _root = directory;
    return directory;
  }

  File _indexFile(Directory root) => File('${root.path}/$indexFileName');

  @override
  Future<List<MediaItem>> load() async {
    final root = await _ensureRoot();
    final indexFile = _indexFile(root);
    if (!indexFile.existsSync()) {
      return const <MediaItem>[];
    }
    try {
      final decoded = jsonDecode(await indexFile.readAsString());
      if (decoded is! List<dynamic>) {
        return const <MediaItem>[];
      }
      final items = <MediaItem>[];
      for (final entry in decoded) {
        if (entry is! Map<String, dynamic>) {
          continue;
        }
        try {
          final item = MediaItem.fromJson(entry);
          if (File(item.localPath).existsSync()) {
            items.add(item);
          }
        } on FormatException catch (error) {
          _logger.warning('Skipped a malformed media entry', name: 'gallery', error: error);
        }
      }
      items.sort((a, b) => b.capturedAt.compareTo(a.capturedAt));
      return items;
    } on FileSystemException catch (error) {
      _logger.warning('Media index could not be read', name: 'gallery', error: error);
      return const <MediaItem>[];
    } on FormatException catch (error) {
      _logger.warning('Media index was not valid JSON', name: 'gallery', error: error);
      return const <MediaItem>[];
    }
  }

  @override
  Future<MediaItem> save(MediaTransfer transfer) async {
    final root = await _ensureRoot();
    final id = _idGenerator.next();
    final safeName = PathSafety.safeFileName(transfer.fileName, fallback: 'media');
    final extension = PathSafety.extensionOf(safeName, fallback: transfer.isVideo ? '.mp4' : '.jpg');
    final file = PathSafety.resolveInside(root, '$id$extension');
    try {
      await file.writeAsBytes(transfer.bytes, flush: true);
    } on FileSystemException catch (error) {
      throw AppFailure.fromException(error).withMessage('The photo could not be saved on this device.');
    }

    final item = MediaItem(
      id: id,
      kind: transfer.isVideo ? MediaKind.video : MediaKind.photo,
      fileName: '$id$extension',
      mimeType: transfer.mimeType,
      byteSize: transfer.bytes.lengthInBytes,
      capturedAt: transfer.capturedAt,
      localPath: file.path,
      zoom: transfer.zoom,
    );

    final items = await load();
    await _writeIndex(root, <MediaItem>[item, ...items]);
    _logger.info('Saved media ${item.kind.name} (${item.sizeLabel})', name: 'gallery');
    return item;
  }

  @override
  Future<void> delete(String id) async {
    final root = await _ensureRoot();
    final items = await load();
    final target = items.where((item) => item.id == id).firstOrNull;
    if (target == null) {
      return;
    }
    final file = File(target.localPath);
    if (PathSafety.isInside(root, file) && file.existsSync()) {
      try {
        await file.delete();
      } on FileSystemException catch (error) {
        throw AppFailure.fromException(error).withMessage('That file could not be deleted.');
      }
    }
    await _writeIndex(root, items.where((item) => item.id != id).toList(growable: false));
  }

  @override
  Future<void> clearAll() async {
    final root = await _ensureRoot();
    final items = await load();
    for (final item in items) {
      final file = File(item.localPath);
      if (PathSafety.isInside(root, file) && file.existsSync()) {
        try {
          await file.delete();
        } on FileSystemException catch (error) {
          _logger.warning('Could not delete a media file', name: 'gallery', error: error);
        }
      }
    }
    await _writeIndex(root, const <MediaItem>[]);
  }

  @override
  Future<File> fileFor(MediaItem item) async {
    final root = await _ensureRoot();
    final file = File(item.localPath);
    if (!PathSafety.isInside(root, file) || !file.existsSync()) {
      throw const AppFailure(
        kind: FailureKind.storage,
        message: 'That file is no longer on this device.',
      );
    }
    return file;
  }

  Future<void> _writeIndex(Directory root, List<MediaItem> items) async {
    final indexFile = _indexFile(root);
    final temporary = File('${indexFile.path}.tmp');
    final encoded = jsonEncode(items.map((item) => item.toJson()).toList(growable: false));
    try {
      await temporary.writeAsString(encoded, flush: true);
      await temporary.rename(indexFile.path);
    } on FileSystemException catch (error) {
      throw AppFailure.fromException(error).withMessage('The gallery could not be updated.');
    }
  }
}
