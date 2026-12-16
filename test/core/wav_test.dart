import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:novum_eye/core/utils/wav.dart';

void main() {
  test('writes a valid RIFF header for 16 kHz mono', () {
    final pcm = Uint8List.fromList(List<int>.generate(320, (index) => 0));
    final wav = WavEncoder.encodePcm16(pcm);

    expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
    expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
    expect(wav.lengthInBytes, 44 + 320);

    final view = ByteData.sublistView(wav);
    expect(view.getUint16(22, Endian.little), 1, reason: 'mono');
    expect(view.getUint32(24, Endian.little), 16000);
    expect(view.getUint32(40, Endian.little), 320);
  });

  test('describes the file it wrote', () {
    final pcm = Uint8List.fromList(List<int>.filled(640, 0));
    final wav = WavEncoder.encodePcm16(pcm, sampleRate: 16000);
    final described = WavEncoder.describe(wav);
    expect(described, isNotNull);
    expect(described!.sampleRate, 16000);
    expect(described.channels, 1);
    expect(described.dataLength, 640);
  });

  test('rejects a file that is not a WAV', () {
    expect(WavEncoder.describe(Uint8List.fromList(<int>[1, 2, 3, 4])), isNull);
  });
}
