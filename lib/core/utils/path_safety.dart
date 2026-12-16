import 'dart:io';

/// Guards every file the app writes.
///
/// Names that arrive from a device, a server or a share sheet are untrusted:
/// they can contain `..`, a second extension, a path separator or a reserved
/// Windows device name. A file always lands inside the directory the app chose
/// for it, and nowhere else.
class PathSafety {
  const PathSafety._();

  static final RegExp _reservedWindowsNames = RegExp(
    r'^(con|prn|aux|nul|com[1-9]|lpt[1-9])(\..*)?$',
    caseSensitive: false,
  );

  static const int maxFileNameLength = 120;

  /// Turns any candidate into a safe single-segment file name.
  static String safeFileName(String candidate, {String fallback = 'media'}) {
    final withoutDirectories = candidate.split(RegExp(r'[/\\]')).last;
    final withoutControl = withoutDirectories.replaceAll(RegExp(r'[\x00-\x1f\x7f]'), '');
    final withoutTraversal = withoutControl.replaceAll('..', '');
    var cleaned = withoutTraversal.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    cleaned = cleaned.replaceAll(RegExp(r'^[._]+'), '');
    if (cleaned.length > maxFileNameLength) {
      final dot = cleaned.lastIndexOf('.');
      if (dot > 0) {
        final extension = cleaned.substring(dot);
        final base = cleaned.substring(0, dot);
        final keep = maxFileNameLength - extension.length;
        cleaned = '${base.substring(0, keep < 0 ? 0 : keep)}$extension';
      } else {
        cleaned = cleaned.substring(0, maxFileNameLength);
      }
    }
    if (cleaned.isEmpty || _reservedWindowsNames.hasMatch(cleaned)) {
      return fallback;
    }
    return cleaned;
  }

  /// Resolves [fileName] inside [directory] and refuses anything that escapes.
  static File resolveInside(Directory directory, String fileName) {
    final safeName = safeFileName(fileName);
    final root = directory.absolute.path;
    final resolved = File('$root${Platform.pathSeparator}$safeName').absolute;
    final normalizedRoot = Directory(root).absolute.path;
    if (!resolved.path.startsWith('$normalizedRoot${Platform.pathSeparator}')) {
      throw FileSystemException('Refusing to write outside the app directory.', resolved.path);
    }
    return resolved;
  }

  /// True when [file] sits inside [directory]; used before deleting or sharing.
  static bool isInside(Directory directory, File file) {
    final root = directory.absolute.path;
    final path = file.absolute.path;
    return path.startsWith('$root${Platform.pathSeparator}');
  }

  static String extensionOf(String fileName, {String fallback = '.bin'}) {
    final dot = fileName.lastIndexOf('.');
    if (dot <= 0 || dot == fileName.length - 1) {
      return fallback;
    }
    final extension = fileName.substring(dot).toLowerCase();
    if (extension.length > 8) {
      return fallback;
    }
    return extension;
  }
}
