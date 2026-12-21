// The look of a blast and a rocket: puffs of fire and smoke as small cubes, a flash of light where a blast opens, a
// smoke trail behind a rocket in flight, and the camera shaking with blasts close to it; and drops of blood where the
// character is hurt.

import 'dart:math' as math;

import 'package:ent_flutter/ent_flutter.dart';

/// Cubes that fly, slow down, fall by [gravity], change color and size, and vanish when their time is up, drawn as one
/// instanced mesh with [material]; at [capacity], new ones replace the oldest.
class Puffs extends InstancedMesh {
  Puffs(Material material, this.capacity, {this.drag = 2, this.gravity = 0})
    : super(BoxGeometry(1, 1, 1), material, capacity) {
    count = 0;
    frustumCulled = false;
    setColorAt(0, Color(0xffffff));
  }

  final int capacity;

  /// How fast puffs lose their speed: the share they keep after a second is e^-drag.
  final double drag;

  /// How fast puffs fall, in voxels per second squared.
  final double gravity;

  final List<_Puff> _puffs = [];

  /// Starts a puff at [position] moving at [velocity] for [life] seconds: its edge goes from [from] to [to] and its
  /// color from [start] to [end], and it shrinks away over the last quarter of its life.
  void emit(
    Vector3 position,
    Vector3 velocity, {
    required double life,
    required double from,
    required double to,
    required int start,
    required int end,
    double spin = 0,
  }) {
    if (_puffs.length == capacity) {
      _puffs.removeAt(0);
    }

    _puffs.add(_Puff(position.clone(), velocity.clone(), life, from, to, Color(start), Color(end), spin));
  }

  /// Moves every puff on by [delta] seconds.
  void update(double delta) {
    _puffs.removeWhere((puff) => (puff.age += delta) >= puff.life);

    // With no puff alive and none shown, nothing changes, so nothing is sent to the GPU again.
    if (_puffs.length + count == 0) {
      return;
    }

    final scale = Vector3();
    final turn = Quaternion();

    for (final (index, puff) in _puffs.indexed) {
      final t = puff.age / puff.life;
      puff.velocity
        ..multiplyScalar(math.exp(-drag * delta))
        ..y -= gravity * delta;
      puff.position.addScaledVector(puff.velocity, delta);
      scale.setScalar((puff.from + (puff.to - puff.from) * t) * math.min(1, (1 - t) * 4));
      turn.setFromAxisAngle(Vector3(0, 1, 0), puff.spin * puff.age);
      setMatrixAt(index, Matrix4().compose(puff.position, turn, scale));
      setColorAt(index, puff.start.clone().lerp(puff.end, t));
    }

    count = _puffs.length;
    instanceMatrix.needsUpdate = true;
    instanceColor!.needsUpdate = true;
  }
}

// One puff: where it is, how it moves, how long it lives and has lived, how its size and color change, how fast it
// turns about y.
class _Puff {
  _Puff(this.position, this.velocity, this.life, this.from, this.to, this.start, this.end, this.spin);

  final Vector3 position;
  final Vector3 velocity;
  final double life;
  final double from;
  final double to;
  final Color start;
  final Color end;
  final double spin;
  double age = 0;
}

/// Fire, smoke and a flash of light, in a voxel world's coordinates (add it to the world), and a shake for the camera.
class Effects extends Object3D {
  Effects({math.Random? random}) : _random = random ?? math.Random() {
    // The flash stays in the scene, dark between blasts, so the scene's lights never change in number.
    flash
      ..intensity = 0
      ..castShadow = false;
    add(fire);
    add(smoke);
    add(blood);
    add(flash);
  }

  /// Unlit, so it glows, from pale yellow to deep red.
  final Puffs fire = Puffs(MeshBasicMaterial(), 256, drag: 4);

  /// Lit grey puffs that rise and spread.
  final Puffs smoke = Puffs(MeshStandardMaterial({'roughness': 1}), 768, drag: 1.5);

  /// Small dark red drops that spray out and fall.
  final Puffs blood = Puffs(MeshStandardMaterial({'roughness': 0.4}), 256, drag: 0.5, gravity: 30);

  /// How many drops of blood a point of health lost sheds, and the most at once.
  static const drops = 0.8;
  static const gush = 40;

  // The drops owed but not yet shed: a part of one, from small hurts such as drowning's, which come a frame at a time.
  double _owed = 0;

  /// The light of the latest blast, fading out.
  final PointLight flash = PointLight(0xffb060, 0, 40, 2);

  /// How hard the camera shakes, in radians, fading out.
  double shake = 0;

  final math.Random _random;

  /// The flash's strength at its brightest.
  static const brightest = 250.0;

  // A vector at random, each component between -1 and 1.
  Vector3 _scatter() {
    return Vector3(_random.nextDouble() * 2 - 1, _random.nextDouble() * 2 - 1, _random.nextDouble() * 2 - 1);
  }

  /// A blast at [center] that blew [voxels] voxels away, [distance] from the camera: fire and smoke burst out in
  /// proportion, the flash lights up and the camera shakes, less from afar.
  void blast(Vector3 center, int voxels, double distance) {
    final strength = math.min(1.0, voxels / 400 + 0.3);

    flash
      ..position.copy(center).add(Vector3(0, 1.5, 0))
      ..intensity = brightest * strength;
    shake = math.max(shake, 0.05 * strength / (1 + distance / 25));

    // A bright core of cubes, then fire flung out, then smoke rising slowly from where it was.
    for (var k = 0; k < 8; k++) {
      fire.emit(
        center.clone().add(_scatter().multiplyScalar(1.2)),
        _scatter().multiplyScalar(3),
        life: 0.15 + _random.nextDouble() * 0.1,
        from: (1.5 + _random.nextDouble()) * strength,
        to: 0.8,
        start: 0xffffff,
        end: 0xffc040,
        spin: _random.nextDouble() * 6 - 3,
      );
    }

    for (var k = 0; k < (40 * strength).round(); k++) {
      fire.emit(
        center.clone().add(_scatter()),
        _scatter().multiplyScalar(16)..y = 4 + _random.nextDouble() * 12,
        life: 0.35 + _random.nextDouble() * 0.35,
        from: 0.6 + _random.nextDouble() * 0.7,
        to: 0.2,
        start: 0xffc830,
        end: 0xa01c06,
        spin: _random.nextDouble() * 4 - 2,
      );
    }

    for (var k = 0; k < (24 * strength).round(); k++) {
      smoke.emit(
        center.clone().add(_scatter().multiplyScalar(2)),
        _scatter().multiplyScalar(4)..y = 2 + _random.nextDouble() * 3,
        life: 1.4 + _random.nextDouble() * 1.2,
        from: 0.4 + _random.nextDouble() * 0.3,
        to: 1 + _random.nextDouble() * 0.6,
        start: 0x6e6b68,
        end: 0xc2c0bc,
        spin: _random.nextDouble() - 0.5,
      );
    }
  }

  /// One frame of a rocket's trail: a flame at its tail, at [position], flying along [velocity], and smoke left
  /// behind.
  void trail(Vector3 position, Vector3 velocity) {
    final tail = position.clone().addScaledVector(velocity.clone().normalize(), -0.45);

    fire.emit(tail, Vector3(), life: 0.08, from: 0.35, to: 0.15, start: 0xffd040, end: 0xff6018);
    smoke.emit(
      tail.add(_scatter().multiplyScalar(0.1)),
      _scatter()..y = 0.8,
      life: 1.2 + _random.nextDouble() * 0.6,
      from: 0.25,
      to: 0.9,
      start: 0xd8d6d2,
      end: 0xaaa8a4,
    );
  }

  /// Sheds blood at [position] for [amount] health lost: [drops] for each point, at most [gush] at once, spraying out
  /// and up, then falling.
  void bleed(Vector3 position, double amount) {
    _owed = math.min(_owed + amount * drops, gush.toDouble());

    for (; _owed >= 1; _owed--) {
      blood.emit(
        position.clone().add(_scatter().multiplyScalar(0.25)),
        _scatter().multiplyScalar(3)..y = 3 + _random.nextDouble() * 4,
        life: 0.5 + _random.nextDouble() * 0.2,
        from: 0.12 + _random.nextDouble() * 0.06,
        to: 0.08,
        start: 0xc01818,
        end: 0x600808,
        spin: _random.nextDouble() * 8 - 4,
      );
    }
  }

  /// Moves fire and smoke on by [delta] seconds and fades the flash and the shake.
  void update(double delta) {
    fire.update(delta);
    smoke.update(delta);
    blood.update(delta);
    flash.intensity *= math.exp(-12 * delta);
    shake *= math.exp(-6 * delta);
  }

  /// Turns [camera] off its aim by the shake, at random; the next aim (OrbitControls' lookAt) undoes it.
  void jolt(Camera camera) {
    if (shake < 1e-4) {
      return;
    }

    camera
      ..rotateX((_random.nextDouble() * 2 - 1) * shake)
      ..rotateY((_random.nextDouble() * 2 - 1) * shake);
  }
}
