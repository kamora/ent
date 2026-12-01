import 'dart:typed_data';

import 'package:ent_audio/src/buffer.dart';
import 'package:test/test.dart';

/// A 16-bit PCM WAV file holding [samples], interleaved over [channels].
Uint8List wav(List<int> samples, {int channels = 1, int rate = 48000}) {
  final data = ByteData(44 + samples.length * 2);
  final text = 'RIFF....WAVEfmt ';

  for (var i = 0; i < text.length; i++) {
    data.setUint8(i, text.codeUnitAt(i));
  }

  data
    ..setUint32(4, 36 + samples.length * 2, Endian.little)
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 1, Endian.little)
    ..setUint16(22, channels, Endian.little)
    ..setUint32(24, rate, Endian.little)
    ..setUint32(28, rate * channels * 2, Endian.little)
    ..setUint16(32, channels * 2, Endian.little)
    ..setUint16(34, 16, Endian.little)
    ..setUint32(36, 0x61746164, Endian.little)
    ..setUint32(40, samples.length * 2, Endian.little);

  for (var i = 0; i < samples.length; i++) {
    data.setInt16(44 + i * 2, samples[i], Endian.little);
  }

  return data.buffer.asUint8List();
}

void main() {
  // As Chrome converts them: negative values by 1 / 32768, positive ones by 1 / 32767.
  double float(int s) => (Float32List(1)..[0] = s < 0 ? s * (1 / 32768) : s * (1 / 32767))[0];

  test('decodes 16-bit samples exactly at the file rate', () {
    final samples = [0, 16384, -16384, 32767, -32768, 1, -1, 1000];
    final buffer = NativeBuffer.decode(wav(samples, channels: 2, rate: 44100));

    expect(buffer.numberOfChannels, 2);
    expect(buffer.sampleRate, 44100);
    expect(buffer.length, 4);
    expect(buffer.duration, 4 / 44100);
    expect(buffer.getChannelData(0), [for (var i = 0; i < 8; i += 2) float(samples[i])]);
    expect(buffer.getChannelData(1), [for (var i = 1; i < 8; i += 2) float(samples[i])]);
  });

  test('converts to the asked rate and keeps the channels', () {
    final buffer = NativeBuffer.decode(wav(List.filled(24000, 8192)), 48000);

    expect(buffer.numberOfChannels, 1);
    expect(buffer.sampleRate, 48000);
    expect(buffer.length, 24000);
    expect(buffer.duration, 0.5);

    final low = NativeBuffer.decode(wav(List.filled(24000, 8192)), 24000);

    expect(low.length, 12000);
    // Chrome's sinc resampler passes a constant a little below its level; decode_test.dart compares it exactly.
    expect(low.getChannelData(0)[6000], closeTo(8192 / 32767, 1e-4));
  });

  test('throws on data that is not audio', () {
    expect(() => NativeBuffer.decode(Uint8List.fromList(List.filled(64, 7))), throwsFormatException);
  });
}
