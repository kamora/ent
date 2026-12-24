// What a shot leaves behind: its sound, made here rather than loaded (a sharp crack over a short body, with the yard
// answering a moment later), and where it hits, a dark mark on the surface, a puff of dust and a tick heard from there.

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ent_audio/ent_audio.dart';
import 'package:ent_flutter/ent_flutter.dart';

/// The shots' sounds, heard by a listener on the camera.
class Sounds {
  Sounds._(this.listener, this.bang, this.tick);

  /// The sounds heard from [camera], or `null` when there is no output device to play on.
  static Sounds? create(Camera camera) {
    try {
      final listener = AudioListener();
      camera.add(listener);
      final context = listener.context as NativeAudioContext;

      // The first HRTF panner builds the database every later one shares: build it while the app starts.
      context.createPanner().panningModel = 'HRTF';

      return Sounds._(listener, _bang(context), _tick(context));
    } on StateError {
      return null;
    }
  }

  final AudioListener listener;

  /// A shot, as the one who fires hears it.
  final AudioBuffer bang;

  /// A bullet striking something.
  final AudioBuffer tick;

  final math.Random _random = math.Random(3);

  /// Plays a shot on the camera, and forgets it in [game] once it has played.
  void fire(Game game) {
    final sound = Sound(listener)
      ..setBuffer(bang)
      ..setVolume(0.8)
      ..setPlaybackRate(0.96 + _random.nextDouble() * 0.08);

    listener.parent!.add(sound);
    sound.play();
    game.after(1.2, () => sound.parent?.remove(sound));
  }

  /// Plays a strike at [at], in the world's space, and forgets it in [game] once it has played.
  void strike(Game game, Object3D world, Vector3 at) {
    final sound = PositionalSound(listener)
      ..setBuffer(tick)
      ..setRefDistance(4)
      ..setVolume(0.7)
      ..setPlaybackRate(0.8 + _random.nextDouble() * 0.4);

    sound.position.copy(at);
    world.add(sound);
    sound.play();
    game.after(0.6, () => world.remove(sound));
  }

  static AudioBuffer _bang(NativeAudioContext context) {
    final rate = context.sampleRate;
    final buffer = context.createBuffer(1, (1.1 * rate).round(), rate);
    final data = buffer.getChannelData(0);
    final random = math.Random(5);
    var low = 0.0;
    var body = 0.0;
    var phase = 0.0;

    for (var i = 0; i < data.length; i++) {
      final t = i / rate;
      final noise = random.nextDouble() * 2 - 1;

      // The crack: bright noise gone in a few milliseconds. The body: noise under 1.2 kHz, gone in a tenth of a
      // second. A thump falling from 160 Hz under both.
      low += (1 - math.exp(-2 * math.pi * 1200 / rate)) * (noise - low);
      phase += 2 * math.pi * (60 + 100 * math.exp(-t * 30)) / rate;
      // The yard answers: the shot's body again, dull and faint, from 0.14 seconds on, fading over most of a second.
      body += (1 - math.exp(-2 * math.pi * 500 / rate)) * (noise - body);

      data[i] =
          math.min(1.0, t / 0.0005) *
          (1.3 * (noise - low) * math.exp(-t * 90) +
              1.4 * low * math.exp(-t * 22) +
              0.8 * math.sin(phase) * math.exp(-t * 25) +
              (t < 0.14 ? 0.0 : 0.35 * body * math.exp(-(t - 0.14) * 5)));
    }

    return buffer;
  }

  static AudioBuffer _tick(NativeAudioContext context) {
    final rate = context.sampleRate;
    final buffer = context.createBuffer(1, (0.3 * rate).round(), rate);
    final data = buffer.getChannelData(0);
    final random = math.Random(9);
    var low = 0.0;

    // A short knock of noise under 3 kHz with a ring at 1.9 kHz.
    for (var i = 0; i < data.length; i++) {
      final t = i / rate;
      low += (1 - math.exp(-2 * math.pi * 3000 / rate)) * (random.nextDouble() * 2 - 1 - low);
      data[i] = (1.2 * low * math.exp(-t * 60) + 0.3 * math.sin(2 * math.pi * 1900 * t) * math.exp(-t * 35));
    }

    return buffer;
  }
}

/// Marks and dust where shots hit, kept to the latest [limit] marks.
class Impacts extends Group {
  Impacts({this.limit = 64});

  final int limit;

  final List<Mesh> _marks = [];

  final List<({Mesh mesh, Vector3 velocity, double life})> _dust = [];

  static final PlaneGeometry _mark = PlaneGeometry(0.14, 0.14);

  static final BoxGeometry _grain = BoxGeometry(0.06, 0.06, 0.06);

  /// A dark round spot fading out at its edge.
  static final MeshBasicMaterial _spot = MeshBasicMaterial({
    'map': _hole(),
    'transparent': true,
    'depthWrite': false,
    'polygonOffset': true,
    'polygonOffsetFactor': -2,
    'polygonOffsetUnits': -2,
  });

  final math.Random _random = math.Random(13);

  static DataTexture _hole() {
    const size = 32;
    final data = Uint8List(size * size * 4);

    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        final r = math.sqrt(math.pow(x - size / 2 + 0.5, 2) + math.pow(y - size / 2 + 0.5, 2)) / (size / 2);
        data.setAll((y * size + x) * 4, [18, 16, 14, ((1 - r).clamp(0.0, 0.35) / 0.35 * 235).round()]);
      }
    }

    return DataTexture(data, size, size)
      ..colorSpace = SRGBColorSpace
      ..magFilter = LinearFilter
      ..minFilter = LinearFilter
      ..needsUpdate = true;
  }

  /// Marks the surface at [point], whose outward normal is [normal], and throws dust off it.
  void hit(Vector3 point, Vector3 normal) {
    final mark = Mesh(_mark, _spot)
      ..position.copy(point).addScaledVector(normal, 0.004)
      ..lookAt(point.clone().add(normal))
      ..rotateZ(_random.nextDouble() * math.pi * 2);
    add(mark);
    _marks.add(mark);

    if (_marks.length > limit) {
      remove(_marks.removeAt(0));
    }

    for (var k = 0; k < 7; k++) {
      final grain = Mesh(
        _grain,
        MeshBasicMaterial({'color': 0xb8b0a2, 'transparent': true, 'opacity': 0.9, 'depthWrite': false}),
      )..position.copy(point);
      add(grain);
      _dust.add((
        mesh: grain,
        velocity: normal.clone().multiplyScalar(1 + _random.nextDouble() * 2)
          ..add(Vector3(_random.nextDouble() - 0.5, _random.nextDouble() * 0.8, _random.nextDouble() - 0.5)),
        life: 0.5 + _random.nextDouble() * 0.3,
      ));
    }
  }

  /// Moves the dust on by [delta] seconds: it slows, falls and fades.
  void update(double delta) {
    for (var k = _dust.length - 1; k >= 0; k--) {
      final (:mesh, :velocity, :life) = _dust[k];
      final left = life - delta;

      if (left <= 0) {
        remove(mesh);
        (mesh.material as Material).dispose();
        _dust.removeAt(k);
        continue;
      }

      velocity
        ..multiplyScalar(math.max(0, 1 - 3 * delta))
        ..y -= 4 * delta;
      mesh.position.addScaledVector(velocity, delta);
      (mesh.material as MeshBasicMaterial).opacity = math.min(0.9, left * 1.8);
      _dust[k] = (mesh: mesh, velocity: velocity, life: left);
    }
  }
}
