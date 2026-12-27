import 'dart:math' as math;

import 'package:ent_flutter/ent_flutter.dart';

/// What the revolver in hand is doing.
enum Handling { ready, reloading }

/// The player's gloved arms and their revolver, from DJMaesen's "revolver animated", hanging from the camera so they
/// stay in view wherever it looks: both hands hold it out ahead. Its one animation is cut in two: a shot, which pulls
/// the trigger, drops the hammer, turns the cylinder and kicks the revolver up, with fire and light at the muzzle; and
/// the reload, which swings the cylinder out, throws the spent rounds out, puts six fresh ones in one by one, closes the
/// cylinder and spins it. The animation pushes the rounds out and back in; here they leave, as casings that fall to the
/// ground, and each chamber stays empty until its fresh round goes in.
class Weapon {
  /// Hangs [rig] (the arms and revolver's glTF) from [camera], its eye on the camera; [world] is the scene.
  Weapon(this.camera, GLTF rig, this.world) : model = rig.scene! {
    camera
      ..add(held)
      ..add(flash);
    held
      ..add(model)
      ..scale.set(magnify, magnify, 1);

    // The rig's eye, an empty, on the camera: the model goes where the eye's inverse puts it.
    model.updateMatrixWorld(true);
    model.getObjectByName('Eye')!.matrixWorld.clone().invert().decompose(model.position, model.quaternion, model.scale);
    mixer = AnimationMixer(model);
    // The glTF holds one animation for each moving part, all over the same timeline: one clip of them all.
    final all = AnimationClip('All', rig.animations.first.duration, [
      for (final clip in rig.animations) ...clip.tracks,
    ]);
    shot = mixer.clipAction(AnimationUtils.subclip(all, 'Shot', 0, 14, frames))!
      ..setLoop(LoopOnce)
      ..clampWhenFinished = true;
    cycle = mixer.clipAction(AnimationUtils.subclip(all, 'Reload', 15, 270, frames))!
      ..setLoop(LoopOnce)
      ..clampWhenFinished = true
      ..timeScale = pace;
    _rest();

    model.traverse((part) {
      part
        ..frustumCulled = false
        ..castShadow = false
        ..receiveShadow = false;
    });

    // The muzzle: the middle of the revolver's frontmost vertices, as it is held; the fire hangs there, on the
    // revolver, so it follows the kick.
    camera.updateMatrixWorld(true);
    base = model.getObjectByName('base')!;
    final points = <Vector3>[];
    base.traverse((part) {
      if (part is Mesh) {
        final position = part.geometry.attributes['position'] as BufferAttribute;

        for (var i = 0; i < position.count; i++) {
          points.add(
            camera.worldToLocal(
              part.localToWorld(
                Vector3(position.getX(i).toDouble(), position.getY(i).toDouble(), position.getZ(i).toDouble()),
              ),
            ),
          );
        }
      }
    });
    final front = points.map((point) => point.z).reduce(math.min);
    final tip = points.where((point) => point.z < front + 0.01).toList();
    final muzzle = Vector3();

    for (final point in tip) {
      muzzle.addScaledVector(point, 1 / tip.length);
    }

    camera.add(fire);
    fire
      ..position.copy(muzzle)
      ..visible = false;
    camera.updateMatrixWorld(true);
    base.attach(fire);
  }

  final PerspectiveCamera camera;

  final Object3D world;

  /// The arms and the revolver, as the glTF has them.
  final Object3D model;

  /// The arms and the revolver drawn as a narrower view would draw them: stretched across and up the view by
  /// [magnify], not in depth, so they show larger and the upper arms stay out of the view.
  final Group held = Group();

  /// How much larger the arms and revolver show than the world around: a 50° view's against the camera's 70°.
  static const magnify = 1.5;

  /// The revolver's frame, which the muzzle's fire hangs from.
  late final Object3D base;

  /// The six rounds in the cylinder, in the order the reload puts them back.
  late final List<Object3D> rounds = [for (var k = 1; k <= capacity; k++) model.getObjectByName('bullet$k')!];

  /// The reload's frames, on the animation's timeline: the ejector has pushed the rounds out by [thrown], and the k-th
  /// fresh round (from 0) leaves the hand for its chamber at [refilled] plus [every] times k.
  static const thrown = 43.0;
  static const refilled = 52.0;
  static const every = 23.0;

  /// A spent casing: a round without its bullet, cut off past [mouth] along the round's length (in its centimetres;
  /// the rim is at -2.2, the bullet from 2.5 to its tip), its open mouth drawn from inside too.
  late final Mesh shell = _cut(rounds.first as Mesh);
  static const mouth = 2.45;

  /// The spent casings falling or lying on the ground, until they are [kept] seconds old.
  final List<Casing> casings = [];
  static const kept = 5.0;

  late final AnimationMixer mixer;

  /// The animation's parts: a shot, whose first frame is also the hold, and the reload.
  late final AnimationAction shot;
  late final AnimationAction cycle;

  /// The animation's frames a second.
  static const frames = 30.0;

  /// How much faster than drawn the reload plays.
  static const pace = 1.5;

  /// How many rounds it holds, and how many spare ones it starts with.
  static const capacity = 6;
  static const spareRounds = 18;

  /// The hits a shot counts for: a creature takes three.
  static const damage = 3;

  /// The shortest time between shots, and how long a reload takes, in seconds: the reload's 255 frames, at [pace]. The
  /// animation goes on past them, the arms swinging once more after the cylinder spins, which the reload leaves out.
  static const interval = 0.55;
  static const reloading = 255 / frames / pace;

  /// How hard a shot kicks the view, and how deep and loud its sound is played: below 1 is deeper and louder.
  static const recoil = 1.5;
  static const loudness = 0.75;

  /// The rounds in it, and the spare ones.
  int loaded = capacity;
  int spare = spareRounds;

  Handling action = Handling.ready;

  /// The muzzle's fire: two crossed glowing quads.
  late final Group fire = _fire();

  /// The light of a shot, which lights the yard around for a moment.
  final PointLight flash = PointLight(0xffc070, 0, 12, 2);

  final math.Random _random = math.Random(17);

  // How long the muzzle's fire still shows, and until it can fire again, in seconds.
  double _burning = 0;
  double _cooling = 0;

  // Seconds into the present reload.
  double _time = 0;

  /// Seconds into the present reload.
  double get reloadTime => _time;

  /// Whether it can fire now.
  bool get ready => action == Handling.ready && _cooling <= 0;

  static Group _fire() {
    final material = MeshBasicMaterial({
      'color': 0xffd080,
      'transparent': true,
      'opacity': 0.9,
      'blending': AdditiveBlending,
      'depthWrite': false,
      'side': DoubleSide,
    });
    final group = Group();

    for (final turn in [0.0, math.pi / 2]) {
      group.add(
        Mesh(PlaneGeometry(0.07, 0.16), material)
          ..rotation.set(math.pi / 2, turn, 0)
          ..position.z = -0.07,
      );
    }

    return group;
  }

  // The hold: the shot's first frame, held, every round in its chamber.
  void _rest() {
    _play(shot);
    shot.paused = true;

    for (final round in rounds) {
      round.visible = true;
    }
  }

  // Plays [action] alone, from its start.
  void _play(AnimationAction action) {
    mixer.stopAllAction();
    action
      ..reset()
      ..paused = false
      ..play();
    mixer.update(0);
  }

  /// Fires, if it can and is loaded: the shot's animation, the muzzle's fire and light. Returns whether it fired; an
  /// empty revolver starts reloading instead.
  bool shoot() {
    if (!ready) {
      return false;
    }

    if (loaded == 0) {
      reload();
      return false;
    }

    loaded--;
    _play(shot);
    _cooling = interval;
    _burning = 0.05;
    fire
      ..visible = true
      ..rotation.z = _random.nextDouble() * math.pi
      ..scale.setScalar((0.8 + _random.nextDouble() * 0.5) * math.sqrt(recoil));
    camera.updateMatrixWorld(true);
    return true;
  }

  /// Starts a reload, if it is not full and there are spare rounds.
  void reload() {
    if (action != Handling.ready) {
      return;
    }

    if (loaded == capacity) {
      return;
    }

    if (spare == 0) {
      return;
    }

    action = Handling.reloading;
    _time = 0;
    _play(cycle);
  }

  /// Back in hand, ready, full.
  void reset() {
    loaded = capacity;
    spare = spareRounds;
    action = Handling.ready;
    _cooling = 0;
    _burning = 0;
    _rest();

    for (final casing in casings) {
      casing.mesh.removeFromParent();
    }

    casings.clear();
  }

  /// The muzzle, in the world's space.
  Vector3 muzzleInWorld() {
    camera.updateMatrixWorld(true);
    return fire.getWorldPosition(Vector3());
  }

  /// Moves on by [delta] seconds: the animation, a reload going on, the fire going out.
  void update(double delta) {
    _cooling -= delta;
    mixer.update(delta);

    if (action == Handling.reloading) {
      _time += delta;
      _empty(delta);
    }

    if (action == Handling.reloading && _time >= reloading) {
      final taken = math.min(capacity - loaded, spare);
      loaded += taken;
      spare -= taken;
      action = Handling.ready;
      _rest();
    }

    _fall(delta);
    _burning -= delta;
    fire.visible = _burning > 0;
    flash.intensity = _burning > 0 ? 6 * recoil : 0;
    flash.position.copy(camera.worldToLocal(muzzleInWorld()));
  }

  // During a reload: once the ejector has pushed the rounds out, they leave as casings, and each chamber shows empty
  // until its fresh round sets off for it.
  void _empty(double delta) {
    final frame = 15 + cycle.time * frames;
    final before = frame - delta * pace * frames;
    camera.updateMatrixWorld(true);

    for (final (k, round) in rounds.indexed) {
      if (before < thrown && frame >= thrown) {
        _throw(round);
      }

      round.visible = frame < thrown || frame >= refilled + every * k;
    }
  }

  // A casing where [round] is, thrown out the way the ejector pushed it, falling with a little spin.
  void _throw(Object3D round) {
    final mesh = shell.clone()..castShadow = true;
    final size = round.getWorldScale(Vector3()).z;
    round.getWorldPosition(mesh.position);
    round.getWorldQuaternion(mesh.quaternion);
    mesh.scale.setScalar(size);
    world.add(mesh);
    final out = Vector3(0, -1, 0).transformDirection(round.parent!.matrixWorld);
    final aside = Vector3(_random.nextDouble() - 0.5, 0, _random.nextDouble() - 0.5);
    casings.add(
      Casing(
        mesh,
        out.multiplyScalar(0.8).addScaledVector(aside, 0.4),
        Vector3(_random.nextDouble() - 0.5, _random.nextDouble() - 0.5, _random.nextDouble() - 0.5)..multiplyScalar(12),
      ),
    );
  }

  static Mesh _cut(Mesh round) {
    final geometry = round.geometry.clone();
    final position = geometry.attributes['position'] as BufferAttribute;
    final index = geometry.index!;
    final kept = <int>[];

    for (var i = 0; i < index.count; i += 3) {
      final corners = [for (var j = i; j < i + 3; j++) index.getX(j).toInt()];
      if (corners.every((corner) => position.getY(corner) < mouth)) {
        kept.addAll(corners);
      }
    }

    geometry.setIndex(kept);
    return Mesh(geometry, (round.material as Material).clone()..side = DoubleSide);
  }

  // The casings fall to the ground, at height 0, lie there on their sides, and go once [kept] seconds old.
  void _fall(double delta) {
    for (final casing in casings) {
      casing.age += delta;

      if (casing.lying) {
        continue;
      }

      casing.velocity.y -= 9.8 * delta;
      casing.mesh.position.addScaledVector(casing.velocity, delta);
      casing.mesh.rotation.set(
        casing.mesh.rotation.x + casing.spin.x * delta,
        casing.mesh.rotation.y + casing.spin.y * delta,
        casing.mesh.rotation.z + casing.spin.z * delta,
      );

      if (casing.mesh.position.y > Casing.radius) {
        continue;
      }

      // Landed: on its side, its length (the round's y) along the ground, turned any way.
      casing.lying = true;
      casing.mesh.position.y = Casing.radius;
      casing.mesh.quaternion
        ..setFromAxisAngle(Vector3(0, 1, 0), _random.nextDouble() * math.pi * 2)
        ..multiply(Quaternion().setFromAxisAngle(Vector3(1, 0, 0), math.pi / 2));
    }

    for (final casing in casings.where((casing) => casing.age > kept)) {
      casing.mesh.removeFromParent();
    }

    casings.removeWhere((casing) => casing.age > kept);
  }
}

/// A spent casing thrown out of the cylinder: its mesh in the world, how fast it moves and spins, and its age in seconds.
class Casing {
  Casing(this.mesh, this.velocity, this.spin);

  final Object3D mesh;
  final Vector3 velocity;
  final Vector3 spin;
  double age = 0;

  /// Whether it has landed and lies still.
  bool lying = false;

  /// How high its middle lies off the ground: about a casing's radius, in metres.
  static const radius = 0.006;
}
