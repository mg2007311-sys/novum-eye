import 'dart:convert';

import 'package:flutter/foundation.dart';

/// One server-sent event: an optional name, the joined data lines and an id.
@immutable
class SseEvent {
  const SseEvent({required this.data, this.event, this.id});

  final String data;
  final String? event;
  final String? id;

  Map<String, dynamic>? dataAsJson() {
    if (data.isEmpty) {
      return null;
    }
    try {
      final decoded = jsonDecode(data);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
    } on FormatException {
      return null;
    }
    return null;
  }

  @override
  String toString() => 'SseEvent(event: ${event ?? 'message'}, bytes: ${data.length})';
}

/// Parses the `text/event-stream` format into [SseEvent]s.
///
/// Written as a plain function over a byte stream so it can be tested without a
/// socket. Decoding happens once for the whole stream, so a multi-byte
/// character split across two network packets is never corrupted.
Stream<SseEvent> decodeSse(Stream<List<int>> bytes) async* {
  String? eventName;
  String? id;
  final dataLines = <String>[];

  await for (final line in bytes.transform(utf8.decoder).transform(const LineSplitter())) {
    if (line.isEmpty) {
      if (dataLines.isNotEmpty || eventName != null) {
        yield SseEvent(data: dataLines.join('\n'), event: eventName, id: id);
      }
      eventName = null;
      id = null;
      dataLines.clear();
      continue;
    }
    if (line.startsWith(':')) {
      continue;
    }
    final separator = line.indexOf(':');
    final field = separator == -1 ? line : line.substring(0, separator);
    var value = separator == -1 ? '' : line.substring(separator + 1);
    if (value.startsWith(' ')) {
      value = value.substring(1);
    }
    switch (field) {
      case 'event':
        eventName = value;
      case 'data':
        dataLines.add(value);
      case 'id':
        id = value;
      default:
        break;
    }
  }

  if (dataLines.isNotEmpty) {
    yield SseEvent(data: dataLines.join('\n'), event: eventName, id: id);
  }
}
