import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:novum_eye/core/network/sse.dart';

Stream<List<int>> chunks(List<String> parts) async* {
  for (final part in parts) {
    yield utf8.encode(part);
  }
}

void main() {
  test('parses named events with JSON data', () async {
    final events = await decodeSse(chunks(<String>[
      'event: delta\ndata: {"text":"Hel"}\n\n',
      'event: delta\ndata: {"text":"lo"}\n\n',
      'event: done\ndata: {}\n\n',
    ])).toList();

    expect(events, hasLength(3));
    expect(events.first.event, 'delta');
    expect(events.first.dataAsJson()?['text'], 'Hel');
    expect(events.last.event, 'done');
  });

  test('joins multiple data lines with a newline', () async {
    final events = await decodeSse(chunks(<String>['data: one\ndata: two\n\n'])).toList();
    expect(events.single.data, 'one\ntwo');
  });

  test('ignores comment lines', () async {
    final events = await decodeSse(chunks(<String>[': keep-alive\n\ndata: x\n\n'])).toList();
    expect(events, hasLength(1));
    expect(events.single.data, 'x');
  });

  test('keeps a multi-byte character split across packets intact', () async {
    final encoded = utf8.encode('data: {"text":"صباح"}\n\n');
    final split = <List<int>>[
      encoded.sublist(0, 14),
      encoded.sublist(14),
    ];
    final events = await decodeSse(Stream<List<int>>.fromIterable(split)).toList();
    expect(events.single.dataAsJson()?['text'], 'صباح');
  });

  test('handles CRLF line endings', () async {
    final events = await decodeSse(chunks(<String>['event: ping\r\ndata: 1\r\n\r\n'])).toList();
    expect(events.single.event, 'ping');
    expect(events.single.data, '1');
  });

  test('emits the last event without a trailing blank line', () async {
    final events = await decodeSse(chunks(<String>['data: last'])).toList();
    expect(events.single.data, 'last');
  });

  test('returns null for data that is not a JSON object', () async {
    final events = await decodeSse(chunks(<String>['data: not json\n\n'])).toList();
    expect(events.single.dataAsJson(), isNull);
  });
}
