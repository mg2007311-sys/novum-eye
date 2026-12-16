import 'dart:typed_data';

/// Wraps raw PCM in a WAV container so a recorder or a pair of glasses can hand
/// the same bytes to the speech endpoint.
class WavEncoder {
  const WavEncoder._();

  static const int _headerSize = 44;

  /// [pcm16] is little-endian signed 16-bit samples.
  static Uint8List encodePcm16(
    Uint8List pcm16, {
    int sampleRate = 16000,
    int channels = 1,
  }) {
    final byteRate = sampleRate * channels * 2;
    final blockAlign = channels * 2;
    final dataLength = pcm16.lengthInBytes;
    final header = ByteData(_headerSize);

    void writeAscii(int offset, String value) {
      for (var index = 0; index < value.length; index++) {
        header.setUint8(offset + index, value.codeUnitAt(index));
      }
    }

    writeAscii(0, 'RIFF');
    header.setUint32(4, 36 + dataLength, Endian.little);
    writeAscii(8, 'WAVE');
    writeAscii(12, 'fmt ');
    header.setUint32(16, 16, Endian.little);
    header.setUint16(20, 1, Endian.little);
    header.setUint16(22, channels, Endian.little);
    header.setUint32(24, sampleRate, Endian.little);
    header.setUint32(28, byteRate, Endian.little);
    header.setUint16(32, blockAlign, Endian.little);
    header.setUint16(34, 16, Endian.little);
    writeAscii(36, 'data');
    header.setUint32(40, dataLength, Endian.little);

    final output = Uint8List(_headerSize + dataLength);
    output.setRange(0, _headerSize, header.buffer.asUint8List());
    output.setRange(_headerSize, output.length, pcm16);
    return output;
  }

  /// Reads back the parameters of a WAV file this app wrote. Used to label a
  /// recording before it is uploaded.
  static ({int sampleRate, int channels, int dataLength})? describe(Uint8List wav) {
    if (wav.lengthInBytes < _headerSize) {
      return null;
    }
    final view = ByteData.sublistView(wav);
    final riff = String.fromCharCodes(wav.sublist(0, 4));
    if (riff != 'RIFF') {
      return null;
    }
    return (
      sampleRate: view.getUint32(24, Endian.little),
      channels: view.getUint16(22, Endian.little),
      dataLength: view.getUint32(40, Endian.little),
    );
  }
}
