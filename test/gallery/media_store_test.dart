import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:novum_eye/features/device/domain/device_models.dart';
import 'package:novum_eye/features/gallery/data/media_store.dart';
import 'package:novum_eye/features/gallery/domain/media_models.dart';


MediaTransfer transfer({String fileName = 'novum_frame.png', bool video = false}) {
  return MediaTransfer(
    transferId: 'transfer-1',
    fileName: fileName,
    mimeType: video ? 'video/mp4' : 'image/png',
    bytes: Uint8List.fromList(List<int>.generate(128, (index) => index)),
    capturedAt: DateTime.utc(2026, 1, 1, 12),
    zoom: ZoomLevel.x5,
  );
}

void main() {
  late Directory root;
  late FileMediaStore store;

  setUp(() {
    root = Directory.systemTemp.createTempSync('novum-media');
    store = FileMediaStore(rootDirectory: () async => root);
  });

  tearDown(() {
    if (root.existsSync()) {
      root.deleteSync(recursive: true);
    }
  });

  test('saves a photo as a file plus an index entry', () async {
    final item = await store.save(transfer());
    expect(File(item.localPath).existsSync(), isTrue);
    expect(File(item.localPath).lengthSync(), 128);
    expect(item.zoom, ZoomLevel.x5);
    expect(item.kind, MediaKind.photo);

    final items = await store.load();
    expect(items, hasLength(1));
    expect(items.single.id, item.id);
  });

  test('never uses a sender-supplied path', () async {
    final item = await store.save(transfer(fileName: '../../etc/passwd'));
    expect(item.localPath.startsWith(root.absolute.path), isTrue);
    expect(item.fileName, isNot(contains('..')));
    expect(item.fileName, isNot(contains('/')));
  });

  test('keeps the newest item first', () async {
    await store.save(transfer(fileName: 'a.png'));
    await Future<void>.delayed(const Duration(milliseconds: 5));
    final second = await store.save(transfer(fileName: 'b.png'));
    final items = await store.load();
    expect(items.first.id, second.id);
  });

  test('deletes a file and its entry', () async {
    final item = await store.save(transfer());
    await store.delete(item.id);
    expect(File(item.localPath).existsSync(), isFalse);
    expect(await store.load(), isEmpty);
  });

  test('ignores an entry whose file has gone', () async {
    final item = await store.save(transfer());
    File(item.localPath).deleteSync();
    expect(await store.load(), isEmpty);
  });

  test('clears everything', () async {
    await store.save(transfer());
    await store.save(transfer(fileName: 'clip.mp4', video: true));
    await store.clearAll();
    expect(await store.load(), isEmpty);
    expect(root.listSync().whereType<File>().where((file) => !file.path.endsWith('.json')), isEmpty);
  });

  test('refuses a file that is not inside the media directory', () async {
    final item = await store.save(transfer());
    final outside = File('${root.parent.path}/outside.png')..writeAsBytesSync(<int>[1, 2, 3]);
    addTearDown(() {
      if (outside.existsSync()) {
        outside.deleteSync();
      }
    });
    final tampered = MediaItem(
      id: item.id,
      kind: item.kind,
      fileName: item.fileName,
      mimeType: item.mimeType,
      byteSize: item.byteSize,
      capturedAt: item.capturedAt,
      localPath: outside.path,
    );
    expect(() => store.fileFor(tampered), throwsA(isA<Object>()));
  });

  test('reads back an index written by a previous run', () async {
    final item = await store.save(transfer());
    final reopened = FileMediaStore(rootDirectory: () async => root);
    final items = await reopened.load();
    expect(items.single.id, item.id);
  });
}
