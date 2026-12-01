import 'dart:math' as math;

import 'package:ent/ent.dart';
import 'package:ent_audio/ent_audio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  test('offline: a tone to the right is louder on the right', () {
    final context = NativeAudioContext.offline();
    AudioContext.setContext(context);
    final listener = AudioListener();
    final buffer = context.createBuffer(1, 4800, 48000);
    final data = buffer.getChannelData(0);

    for (var i = 0; i < data.length; i++) {
      data[i] = math.sin(i * 2 * math.pi * 440 / 48000);
    }

    final holder = Object3D()..position.set(3, 0, -1);
    final sound = PositionalSound(listener)..setBuffer(buffer);
    holder.add(sound);
    sound.play();
    holder.updateMatrixWorld(true);

    final out = context.render(2048);
    double rms(List<double> s) => math.sqrt(s.fold(0.0, (a, x) => a + x * x) / s.length);

    expect(sound.panner.panningModel, 'HRTF');
    expect(rms(out[1]), greaterThan(rms(out[0]) * 1.2));
    AudioContext.setContext(null);
    context.close();
  });

  test('device: plays silently and ends', () async {
    final context = NativeAudioContext();
    final gain = context.createGain()..gain.value = 0;
    var ended = false;

    gain.connect(context.destination);
    context.createBufferSource()
      ..buffer = context.createBuffer(1, context.sampleRate ~/ 5, context.sampleRate)
      ..onended = (() => ended = true)
      ..connect(gain)
      ..start();

    final watch = Stopwatch()..start();

    while (!ended && watch.elapsed < const Duration(seconds: 3)) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }

    expect(ended, isTrue);
    expect(context.currentTime, greaterThanOrEqualTo(0.2 - 1e-9));
    context.close();
  });
}
