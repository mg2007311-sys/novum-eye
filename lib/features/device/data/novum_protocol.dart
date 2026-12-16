import 'package:flutter/foundation.dart';

import '../domain/device_models.dart';

/// The wire format spoken to the glasses over BLE.
///
/// Every message is a packet: two magic bytes, a version, an opcode, a
/// sequence number, a length, the payload and a CRC. Large payloads (a frame, a
/// photo) are split into chunks that the receiver reassembles. The format is
/// deliberately boring and fully unit tested, because a mistake here shows up
/// as a dropped connection on a person's face.
enum NovumOpcode {
  ping(0x01),
  setZoom(0x02),
  captureFrame(0x03),
  audioStart(0x04),
  audioStop(0x05),
  battery(0x10),
  status(0x11),
  frameData(0x12),
  mediaMeta(0x13),
  mediaChunk(0x14),
  audioChunk(0x15),
  fault(0x7F);

  const NovumOpcode(this.code);

  final int code;

  static NovumOpcode fromCode(int code) {
    for (final opcode in NovumOpcode.values) {
      if (opcode.code == code) {
        return opcode;
      }
    }
    throw NovumProtocolException('Unknown opcode 0x${code.toRadixString(16)}');
  }
}

class NovumProtocolException implements Exception {
  const NovumProtocolException(this.message);

  final String message;

  @override
  String toString() => 'NovumProtocolException: $message';
}

@immutable
class NovumPacket {
  const NovumPacket({
    required this.opcode,
    required this.sequence,
    required this.payload,
  });

  static const int magicA = 0x4E;
  static const int magicB = 0x56;
  static const int version = 0x01;
  static const int headerSize = 8;
  static const int maxPayload = 4096;

  final NovumOpcode opcode;
  final int sequence;
  final Uint8List payload;

  Uint8List encode() {
    if (payload.length > maxPayload) {
      throw const NovumProtocolException('Payload is larger than one packet.');
    }
    final total = headerSize + payload.length + 2;
    final bytes = Uint8List(total);
    final view = ByteData.sublistView(bytes);
    bytes[0] = magicA;
    bytes[1] = magicB;
    bytes[2] = version;
    bytes[3] = opcode.code;
    bytes[4] = sequence & 0xFF;
    view.setUint16(5, payload.length, Endian.little);
    bytes.setRange(headerSize, headerSize + payload.length, payload);
    final crc = crc16Ccitt(Uint8List.sublistView(bytes, 2, headerSize + payload.length));
    view.setUint16(headerSize + payload.length, crc, Endian.little);
    return bytes;
  }

  static NovumPacket decode(Uint8List bytes) {
    if (bytes.length < headerSize + 2) {
      throw const NovumProtocolException('Packet is shorter than its header.');
    }
    if (bytes[0] != magicA || bytes[1] != magicB) {
      throw const NovumProtocolException('Packet does not start with the Novum magic bytes.');
    }
    if (bytes[2] != version) {
      throw NovumProtocolException('Unsupported protocol version ${bytes[2]}.');
    }
    final view = ByteData.sublistView(bytes);
    final length = view.getUint16(5, Endian.little);
    if (length > maxPayload || bytes.length != headerSize + length + 2) {
      throw const NovumProtocolException('Packet length does not match its header.');
    }
    final expected = view.getUint16(headerSize + length, Endian.little);
    final actual = crc16Ccitt(Uint8List.sublistView(bytes, 2, headerSize + length));
    if (expected != actual) {
      throw const NovumProtocolException('Checksum mismatch.');
    }
    return NovumPacket(
      opcode: NovumOpcode.fromCode(bytes[3]),
      sequence: bytes[4],
      payload: Uint8List.sublistView(bytes, headerSize, headerSize + length),
    );
  }

  /// Splits a large payload into packets that fit a BLE MTU. Each chunk carries
  /// a 6-byte prefix: a transfer id, the chunk index and a final-chunk flag.
  static List<NovumPacket> fragment({
    required NovumOpcode opcode,
    required Uint8List payload,
    required int transferId,
    int chunkSize = 180,
    int startSequence = 0,
  }) {
    if (chunkSize <= 0 || chunkSize > maxPayload - 6) {
      throw const NovumProtocolException('Chunk size does not fit a packet.');
    }
    final packets = <NovumPacket>[];
    var offset = 0;
    var index = 0;
    while (offset < payload.length) {
      final end = (offset + chunkSize).clamp(0, payload.length);
      final slice = Uint8List.sublistView(payload, offset, end);
      final chunk = Uint8List(6 + slice.length);
      final view = ByteData.sublistView(chunk);
      view.setUint16(0, transferId & 0xFFFF, Endian.little);
      view.setUint16(2, index, Endian.little);
      chunk[4] = end >= payload.length ? 1 : 0;
      chunk[5] = 0;
      chunk.setRange(6, chunk.length, slice);
      packets.add(NovumPacket(
        opcode: opcode,
        sequence: (startSequence + index) & 0xFF,
        payload: chunk,
      ));
      offset = end;
      index++;
    }
    return packets;
  }
}

/// Reassembles chunked transfers and refuses anything that could exhaust memory.
class MediaChunkAssembler {
  MediaChunkAssembler({this.maxTransferBytes = 64 * 1024 * 1024});

  final int maxTransferBytes;
  final Map<int, _PendingTransfer> _pending = <int, _PendingTransfer>{};

  int get pendingTransfers => _pending.length;

  /// Returns the complete payload once the final chunk arrives, otherwise null.
  Uint8List? add(NovumPacket packet) {
    if (packet.payload.length < 6) {
      throw const NovumProtocolException('Chunk is shorter than its prefix.');
    }
    final view = ByteData.sublistView(packet.payload);
    final transferId = view.getUint16(0, Endian.little);
    final index = view.getUint16(2, Endian.little);
    final isFinal = packet.payload[4] == 1;
    final data = Uint8List.sublistView(packet.payload, 6);

    final transfer = _pending.putIfAbsent(transferId, () => _PendingTransfer());
    if (index != transfer.nextIndex) {
      _pending.remove(transferId);
      throw NovumProtocolException('Chunk $index arrived out of order for transfer $transferId.');
    }
    transfer.buffer.addAll(data);
    transfer.nextIndex = index + 1;
    if (transfer.buffer.length > maxTransferBytes) {
      _pending.remove(transferId);
      throw const NovumProtocolException('Transfer is larger than the app accepts.');
    }
    if (!isFinal) {
      return null;
    }
    final bytes = Uint8List.fromList(transfer.buffer);
    _pending.remove(transferId);
    return bytes;
  }

  void reset() => _pending.clear();
}

class _PendingTransfer {
  final List<int> buffer = <int>[];
  int nextIndex = 0;
}

/// CRC-16/CCITT-FALSE, the checksum the glasses firmware uses.
int crc16Ccitt(Uint8List data) {
  var crc = 0xFFFF;
  for (final byte in data) {
    crc ^= byte << 8;
    for (var bit = 0; bit < 8; bit++) {
      if (crc & 0x8000 != 0) {
        crc = (crc << 1) ^ 0x1021;
      } else {
        crc = crc << 1;
      }
      crc &= 0xFFFF;
    }
  }
  return crc;
}

/// The payload of a zoom command: one byte, the factor.
Uint8List encodeZoom(ZoomLevel level) => Uint8List.fromList(<int>[level.factor]);

ZoomLevel decodeZoom(Uint8List payload) {
  if (payload.isEmpty) {
    throw const NovumProtocolException('Zoom payload is empty.');
  }
  return ZoomLevel.fromFactor(payload.first);
}

/// The payload of a battery report: percent, then a charging flag.
Uint8List encodeBattery({required int percent, required bool charging}) {
  if (percent < 0 || percent > 100) {
    throw const NovumProtocolException('Battery percent is outside 0-100.');
  }
  return Uint8List.fromList(<int>[percent, charging ? 1 : 0]);
}

({int percent, bool charging}) decodeBattery(Uint8List payload) {
  if (payload.length < 2) {
    throw const NovumProtocolException('Battery payload is too short.');
  }
  return (percent: payload[0], charging: payload[1] == 1);
}
