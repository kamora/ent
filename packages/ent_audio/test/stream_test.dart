import 'dart:typed_data';

import 'package:ent_audio/ent_audio.dart';
import 'package:test/test.dart';

/// A float WAV of [frames] stereo frames at [rate]: the left channel counts up from 0 by 1/1024 a frame, the right
/// is its negative, so every frame says where it came from.
Uint8List wav(int frames, {int rate = 48000}) {
  final data = ByteData(44 + frames * 8);
  void tag(int at, String s) {
    for (var i = 0; i < 4; i++) {
      data.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  tag(0, 'RIFF');
  data.setUint32(4, 36 + frames * 8, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  data
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 3, Endian.little)
    ..setUint16(22, 2, Endian.little)
    ..setUint32(24, rate, Endian.little)
    ..setUint32(28, rate * 8, Endian.little)
    ..setUint16(32, 8, Endian.little)
    ..setUint16(34, 32, Endian.little);
  tag(36, 'data');
  data.setUint32(40, frames * 8, Endian.little);
  for (var i = 0; i < frames; i++) {
    data
      ..setFloat32(44 + i * 8, i / 1024, Endian.little)
      ..setFloat32(48 + i * 8, -i / 1024, Endian.little);
  }

  return data.buffer.asUint8List();
}

void main() {
  late NativeAudioContext context;

  setUp(() {
    context = NativeAudioContext.offline();
  });

  tearDown(() {
    context.close();
  });

  test('a stream plays its file frame for frame, then ends and says so', () async {
    var ended = 0;
    context.createStreamSource(wav(300))
      ..connect(context.destination)
      ..onended = (() => ended++)
      ..start();
    final out = context.render(512);
    for (var i = 0; i < 300; i++) {
      expect([out[0][i], out[1][i]], [i / 1024, -i / 1024], reason: 'frame $i');
    }

    expect(out[0].sublist(300), everyElement(0));
    await Future<void>.delayed(Duration.zero);
    expect(ended, 1);
  });

  test('a stream starts when and where it is told, and stops when told', () {
    context.createStreamSource(wav(1000))
      ..connect(context.destination)
      ..start(128 / 48000, 10 / 48000)
      ..stop(384 / 48000);
    final out = context.render(512)[0];
    expect(out.sublist(0, 128), everyElement(0));
    expect(out[128], 10 / 1024);
    expect(out[383], 265 / 1024);
    expect(out.sublist(384), everyElement(0));
  });

  test('a looping stream goes on from its start, whole', () {
    context.createStreamSource(wav(200))
      ..connect(context.destination)
      ..loop = true
      ..start();
    final out = context.render(640)[0];
    for (var i = 0; i < 640; i++) {
      expect(out[i], (i % 200) / 1024, reason: 'frame $i');
    }
  });

  test('a stream of another rate plays at the context rate, as long as the file lasts', () {
    context.createStreamSource(wav(44100, rate: 44100))
      ..connect(context.destination)
      ..start();
    final out = context.render(48000 + 1024)[0];
    final last = out.lastIndexWhere((v) => v != 0);
    expect(last, closeTo(48000, 64));

    // Halfway through the second, the file's frame halfway through it.
    expect(out[24000] * 1024, closeTo(22050, 2));
  });

  test('a stream takes no buffer, and a file that is not audio is refused', () {
    final source = context.createStreamSource(wav(10));
    expect(() => source.buffer = context.createBuffer(1, 1, 48000), throwsStateError);
    expect(() => context.createStreamSource(Uint8List.fromList([1, 2, 3, 4])), throwsFormatException);
  });
}
