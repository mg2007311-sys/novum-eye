import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:novum_eye/core/utils/path_safety.dart';

void main() {
  test('strips directory components from a candidate name', () {
    expect(PathSafety.safeFileName('../../etc/passwd'), isNot(contains('/')));
    expect(PathSafety.safeFileName('../../etc/passwd'), isNot(contains('..')));
    expect(PathSafety.safeFileName(r'C:\Windows\system32\evil.dll'), 'evil.dll');
  });

  test('replaces characters that break a file name', () {
    expect(PathSafety.safeFileName('my photo!.png'), 'my_photo_.png');
    expect(PathSafety.safeFileName('../../'), 'media');
  });

  test('refuses reserved Windows device names', () {
    expect(PathSafety.safeFileName('CON'), 'media');
    expect(PathSafety.safeFileName('lpt1.txt'), 'media');
  });

  test('caps the length but keeps the extension', () {
    final long = '${'a' * 300}.png';
    final safe = PathSafety.safeFileName(long);
    expect(safe.length, lessThanOrEqualTo(PathSafety.maxFileNameLength));
    expect(safe.endsWith('.png'), isTrue);
  });

  test('resolves inside the directory and refuses to escape', () {
    final directory = Directory.systemTemp.createTempSync('novum-path');
    addTearDown(() => directory.deleteSync(recursive: true));
    final file = PathSafety.resolveInside(directory, '../../escape.png');
    expect(file.path.startsWith(directory.absolute.path), isTrue);
    expect(file.path, isNot(contains('..')));
  });

  test('knows whether a file sits inside the directory', () {
    final directory = Directory.systemTemp.createTempSync('novum-inside');
    addTearDown(() => directory.deleteSync(recursive: true));
    final inside = File('${directory.path}/a.png');
    final outside = File('${directory.parent.path}/b.png');
    expect(PathSafety.isInside(directory, inside), isTrue);
    expect(PathSafety.isInside(directory, outside), isFalse);
  });

  test('reads a safe extension or falls back', () {
    expect(PathSafety.extensionOf('clip.mp4'), '.mp4');
    expect(PathSafety.extensionOf('no-extension'), '.bin');
    expect(PathSafety.extensionOf('weird.superlongextension'), '.bin');
  });
}
