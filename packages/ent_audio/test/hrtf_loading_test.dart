// Choosing HRTF does not wait for its database: it is built on its own thread, once per rate, as Chromium builds it.
// An offline context waits for it before rendering, so what it renders is panned by HRTF throughout. This file's rate
// is one no other test uses, so the database is built here for the first time.

import 'dart:math' as math;

import 'package:ent/ent.dart';
import 'package:ent_audio/ent_audio.dart';
import 'package:test/test.dart';

/// The root mean square of [samples].
double rms(List<double> samples) => math.sqrt(samples.fold(0.0, (sum, s) => sum + s * s) / samples.length);

void main() {
  test('HRTF is chosen at once, and an offline context waits for its database', () {
    const rate = 32000;
    final context = NativeAudioContext.offline(sampleRate: rate);
    AudioContext.setContext(context);
    addTearDown(() {
      AudioContext.setContext(null);
      context.close();
    });

    final buffer = context.createBuffer(1, rate ~/ 10, rate);
    final data = buffer.getChannelData(0);

    for (var i = 0; i < data.length; i++) {
      data[i] = math.sin(i * 2 * math.pi * 440 / rate);
    }

    final camera = PerspectiveCamera();
    final listener = AudioListener();
    final mesh = Object3D()..position.set(3, 0, -1);
    camera.add(listener);

    // PositionalAudio asks for HRTF; building the database takes about a fifth of a second.
    final watch = Stopwatch()..start();
    final sound = PositionalAudio(listener)..setBuffer(buffer);
    expect(watch.elapsedMilliseconds, lessThan(50));
    expect(sound.panner.panningModel, 'HRTF');

    mesh.add(sound);
    sound.play();
    camera.updateMatrixWorld(true);
    mesh.updateMatrixWorld(true);

    // To the right, so the right ear hears more once HRTF's latency has passed; copied through unpanned while the
    // database was still building, both ears would hear the same.
    final out = context.render(2048);
    expect(rms(out[1].sublist(1024)), greaterThan(rms(out[0].sublist(1024)) * 1.2));
  });
}
