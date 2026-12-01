// The sounds of rockets, made here rather than loaded: a whoosh that flies with each rocket, and the blast where it
// comes down, a burst of noise that falls from a crack to a rumble over a low thump.

import 'dart:math' as math;

import 'package:ent_audio/ent_audio.dart';
import 'package:ent_flutter/ent_flutter.dart';

/// Rockets and their blasts, heard by a listener on the camera.
class Blasts {
  Blasts._(this.listener, this.buffer, this.rush);

  /// Blasts heard from [camera], or `null` when there is no output device to play on.
  static Blasts? create(Camera camera) {
    try {
      final listener = AudioListener();
      camera.add(listener);
      final context = listener.context as NativeAudioContext;

      // The first HRTF panner builds the database every later one shares, which takes about a fifth of a second:
      // build it now, while the app starts, rather than on the first rocket.
      context.createPanner().panningModel = 'HRTF';

      return Blasts._(listener, _boom(context), _whoosh(context));
    } on StateError {
      return null;
    }
  }

  /// The length of a blast, in seconds.
  static const duration = 1.6;

  final AudioListener listener;

  final AudioBuffer buffer;

  /// A rocket's whoosh, which loops while it flies.
  final AudioBuffer rush;

  /// Starts a whoosh that flies with [rocket] until [hush] stops it.
  void whoosh(Object3D rocket) {
    final sound = PositionalSound(listener)
      ..setBuffer(rush)
      ..setLoop(true)
      ..setRefDistance(6)
      ..setVolume(0.5);

    rocket.add(sound);
    sound.play();
  }

  /// Stops the whoosh of [rocket], when it bursts or is lost.
  void hush(Object3D rocket) {
    for (final sound in rocket.children.whereType<PositionalSound>().toList()) {
      sound.stop();
      rocket.remove(sound);
    }
  }

  /// Plays a blast at [at] in [parent]'s space, louder the more [voxels] flew, and removes it from [game] once it has
  /// played.
  void play(Game game, Object3D parent, Vector3 at, int voxels) {
    final sound = PositionalSound(listener)
      ..setBuffer(buffer)
      ..setRefDistance(30)
      ..setVolume(math.min(1, 0.35 + voxels / 800))
      ..setPlaybackRate(0.85 + math.Random().nextDouble() * 0.3);

    sound.position.copy(at);
    parent.add(sound);
    sound.play();
    game.after(duration + 0.2, () => parent.remove(sound));
  }

  static AudioBuffer _boom(NativeAudioContext context) {
    final rate = context.sampleRate;
    final buffer = context.createBuffer(1, (duration * rate).round(), rate);
    final data = buffer.getChannelData(0);
    final random = math.Random(7);
    var low = 0.0;
    var phase = 0.0;

    for (var i = 0; i < data.length; i++) {
      final t = i / rate;

      // Noise through a low-pass filter whose cutoff falls from 3 kHz to about 150 Hz.
      final cutoff = 150 + 2850 * math.exp(-t * 6);
      low += (1 - math.exp(-2 * math.pi * cutoff / rate)) * (random.nextDouble() * 2 - 1 - low);

      // A thump sliding down from 90 Hz.
      phase += 2 * math.pi * (40 + 50 * math.exp(-t * 8)) / rate;

      final attack = math.min(1.0, t / 0.004);
      data[i] = attack * (1.6 * low * math.exp(-t * 2.2) + 0.7 * math.sin(phase) * math.exp(-t * 4));
    }

    return buffer;
  }

  static AudioBuffer _whoosh(NativeAudioContext context) {
    final rate = context.sampleRate;
    final buffer = context.createBuffer(1, (0.8 * rate).round(), rate);
    final data = buffer.getChannelData(0);
    final random = math.Random(11);
    var low = 0.0;
    var lower = 0.0;

    // Noise between about 400 Hz and 2.5 kHz, a low-pass less a slower one, which loops without a click: its seam is
    // no larger a step than any other.
    for (var i = 0; i < data.length; i++) {
      final x = random.nextDouble() * 2 - 1;
      low += (1 - math.exp(-2 * math.pi * 2500 / rate)) * (x - low);
      lower += (1 - math.exp(-2 * math.pi * 400 / rate)) * (low - lower);

      // A flutter of 7.5 Hz, six whole cycles in the loop, so the loop repeats it seamlessly.
      final flutter = 0.75 + 0.25 * math.sin(2 * math.pi * 7.5 * i / rate);
      data[i] = 2.2 * (low - lower) * flutter;
    }

    return buffer;
  }
}
