import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:novum_eye/features/device/data/novum_protocol.dart';
import 'package:novum_eye/features/device/domain/device_models.dart';

void main() {
  test('round-trips a packet', () {
    final packet = NovumPacket(
      opcode: NovumOpcode.setZoom,
      sequence: 7,
      payload: encodeZoom(ZoomLevel.x5),
    );
    final decoded = NovumPacket.decode(packet.encode());
    expect(decoded.opcode, NovumOpcode.setZoom);
    expect(decoded.sequence, 7);
    expect(decodeZoom(decoded.payload), ZoomLevel.x5);
  });

  test('rejects a corrupted checksum', () {
    final bytes = NovumPacket(
      opcode: NovumOpcode.ping,
      sequence: 1,
      payload: Uint8List.fromList(<int>[1, 2, 3]),
    ).encode();
    bytes[bytes.length - 1] ^= 0xFF;
    expect(() => NovumPacket.decode(bytes), throwsA(isA<NovumProtocolException>()));
  });

  test('rejects a packet with the wrong magic bytes', () {
    final bytes = NovumPacket(
      opcode: NovumOpcode.ping,
      sequence: 1,
      payload: Uint8List(0),
    ).encode();
    bytes[0] = 0x00;
    expect(() => NovumPacket.decode(bytes), throwsA(isA<NovumProtocolException>()));
  });

  test('rejects a truncated packet', () {
    expect(() => NovumPacket.decode(Uint8List.fromList(<int>[0x4E, 0x56])), throwsA(isA<NovumProtocolException>()));
  });

  test('rejects an unknown opcode', () {
    final bytes = NovumPacket(
      opcode: NovumOpcode.ping,
      sequence: 1,
      payload: Uint8List(0),
    ).encode();
    bytes[3] = 0x66;
    // Recompute the checksum so only the opcode is wrong.
    final body = Uint8List.sublistView(bytes, 2, bytes.length - 2);
    ByteData.sublistView(bytes).setUint16(bytes.length - 2, crc16Ccitt(body), Endian.little);
    expect(() => NovumPacket.decode(bytes), throwsA(isA<NovumProtocolException>()));
  });

  test('fragments and reassembles a large payload', () {
    final payload = Uint8List.fromList(List<int>.generate(1000, (index) => index % 251));
    final packets = NovumPacket.fragment(
      opcode: NovumOpcode.frameData,
      payload: payload,
      transferId: 42,
      chunkSize: 200,
    );
    expect(packets, hasLength(5));

    final assembler = MediaChunkAssembler();
    Uint8List? result;
    for (final packet in packets) {
      final encoded = NovumPacket.decode(packet.encode());
      result = assembler.add(encoded) ?? result;
    }
    expect(result, isNotNull);
    expect(result, payload);
    expect(assembler.pendingTransfers, 0);
  });

  test('refuses an out-of-order chunk', () {
    final packets = NovumPacket.fragment(
      opcode: NovumOpcode.mediaChunk,
      payload: Uint8List.fromList(List<int>.generate(600, (index) => index % 255)),
      transferId: 3,
      chunkSize: 200,
    );
    final assembler = MediaChunkAssembler();
    assembler.add(packets[0]);
    expect(() => assembler.add(packets[2]), throwsA(isA<NovumProtocolException>()));
    expect(assembler.pendingTransfers, 0);
  });

  test('refuses a transfer larger than the cap', () {
    final assembler = MediaChunkAssembler(maxTransferBytes: 100);
    final packets = NovumPacket.fragment(
      opcode: NovumOpcode.mediaChunk,
      payload: Uint8List.fromList(List<int>.generate(500, (index) => index % 255)),
      transferId: 9,
      chunkSize: 200,
    );
    expect(
      () {
        for (final packet in packets) {
          assembler.add(packet);
        }
      },
      throwsA(isA<NovumProtocolException>()),
    );
  });

  test('encodes and decodes battery reports', () {
    final payload = encodeBattery(percent: 82, charging: true);
    final report = decodeBattery(payload);
    expect(report.percent, 82);
    expect(report.charging, isTrue);
  });

  test('rejects a battery percent outside the range', () {
    expect(() => encodeBattery(percent: 101, charging: false), throwsA(isA<NovumProtocolException>()));
  });

  test('rejects a payload larger than one packet', () {
    expect(
      () => NovumPacket(
        opcode: NovumOpcode.frameData,
        sequence: 1,
        payload: Uint8List(NovumPacket.maxPayload + 1),
      ).encode(),
      throwsA(isA<NovumProtocolException>()),
    );
  });
}
