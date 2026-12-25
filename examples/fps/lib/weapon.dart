import 'dart:math' as math;

import 'package:ent_flutter/ent_flutter.dart';

/// What the revolver in hand is doing.
enum Handling { ready, reloading }

/// The player's arms, from PSX First Person Arms, holding Smith & Wesson's 629 Classic .44 Magnum in the right fist.
/// Both hang from the camera, so they stay in view wherever it looks. A shot kicks the revolver back and up, turns its
/// cylinder and flashes at the muzzle. A reload tilts it, swings the cylinder out and throws the spent rounds out of
/// it; the left hand comes up with a speed loader, puts six fresh rounds in, and drops away; the cylinder closes.
class Weapon {
  /// Hangs [arms] (the arms' glTF scene and [armClips]) from [camera], with [revolver] (its glTF) in the right hand;
  /// [world] is the scene.
  Weapon(this.camera, Object3D arms, List<AnimationClip> armClips, GLTF revolver, this.world)
    : mixer = AnimationMixer(arms),
      model = revolver.scene!,
      clips = revolver.animations {
    // The rig looks along +z from its "camera" bone, 1.743 m up; the camera looks along -z, so the arms turn round
    // and drop by that much.
    arms.position.set(0, -1.743, 0);
    holder
      ..add(arms)
      ..rotation.y = math.pi;
    kick.add(holder);
    camera
      ..add(kick)
      ..add(flash);

    // The revolver's model looks along its -x; turned, it looks along -z, up its +y, as the hold expects.
    model.rotation.y = -math.pi / 2;
    frame.add(model);
    gunMixer = AnimationMixer(model);
    shot = gunMixer.clipAction(clips.firstWhere((clip) => clip.name == 'Full Fire'))!
      ..setLoop(LoopOnce)
      ..clampWhenFinished = false;
    cycle = gunMixer.clipAction(clips.firstWhere((clip) => clip.name == 'Reload'))!..setLoop(LoopOnce);
    rounds = model.getObjectByName('Bullets')!;

    // The speed loader and its rounds lie behind the revolver in the model; they become one piece the left hand
    // holds, kept with the revolver.
    camera.updateMatrixWorld(true);
    frame.add(loader);
    loader
      ..attach(model.getObjectByName('Reloader')!)
      ..attach(model.getObjectByName('Bullets_reload')!);

    // The knife's idle pose closes the right hand into a fist, which holds a revolver's grip as it holds a knife's
    // handle.
    mixer.clipAction(armClips.firstWhere((clip) => clip.name == 'knife_idle'))!.play();
    mixer.setTime(0);
    hand = arms.getObjectByName('handR')!;
    shoulder = arms.getObjectByName('shoulderL')!;
    upper = arms.getObjectByName('upper_armL')!;
    fore = arms.getObjectByName('forearmL')!;
    left = arms.getObjectByName('handL')!;
    camera.updateMatrixWorld(true);
    _grip(arms);
    _aim();
    _measure();
    _cylinder(0);
    frame.add(fire);
    fire
      ..position.copy(muzzle)
      ..visible = false;

    for (final object in [arms, frame]) {
      object.traverse((part) {
        part
          ..frustumCulled = false
          ..castShadow = false
          ..receiveShadow = false;
      });
    }
  }

  final PerspectiveCamera camera;

  final Object3D world;

  final AnimationMixer mixer;

  /// The revolver's model, its clips, and the frame that turns it to look along -z.
  final Object3D model;
  final List<AnimationClip> clips;
  final Group frame = Group();

  late final AnimationMixer gunMixer;

  /// Its clips: a shot, which turns the cylinder and works the hammer; and the reload, which swings the cylinder out
  /// and throws the rounds out of it, driven here step by step.
  late final AnimationAction shot;
  late final AnimationAction cycle;

  /// The six rounds in the cylinder, which the reload clip throws out.
  late final Object3D rounds;

  /// The speed loader with six fresh rounds.
  final Group loader = Group();

  /// What the HUD calls it.
  static const name = '629 Classic';

  /// How many rounds it holds, and how many spare ones it starts with.
  static const capacity = 6;
  static const spareRounds = 18;

  /// The hits a shot counts for: a creature takes three.
  static const damage = 3;

  /// The shortest time between shots, and how long a reload takes, in seconds.
  static const interval = 0.55;
  static const reloading = 3.4;

  /// How hard a shot kicks, and how deep and loud its sound is played: below 1 is deeper and louder.
  static const recoil = 1.5;
  static const loudness = 0.75;

  /// The rounds in it, and the spare ones.
  int loaded = capacity;
  int spare = spareRounds;

  /// Moves the arms back and turns them up while a shot's recoil lasts, and tilts them for a reload.
  final Group kick = Group();

  /// Holds the arms so the revolver points ahead.
  final Group holder = Group();

  late final Object3D hand;

  /// The left arm: its root, folded away but in a reload, and the bones its hand is led by.
  late final Object3D shoulder;
  late final Object3D upper;
  late final Object3D fore;
  late final Object3D left;

  Handling action = Handling.ready;

  /// The middle of the revolver's grip, in [frame]'s space.
  static final Vector3 handle = Vector3(0, 0.035, 0.005);

  /// Where the grip sits in the camera's view, in metres: right of the middle, below it and ahead.
  static final Vector3 rest = Vector3(0.13, -0.15, -0.36);

  /// The muzzle, in [frame]'s space.
  final Vector3 muzzle = Vector3();

  /// Where the left shoulder is put in a reload, in the camera's space.
  static final Vector3 shoulderAt = Vector3(-0.12, -0.3, -0.04);

  // Where the middle of the rounds is once they are in the swung-out cylinder, and where the speed loader's rounds'
  // middle is as it lies, both in the frame's space.
  final Vector3 _chambers = Vector3();
  final Vector3 _carried = Vector3();

  /// The muzzle's fire: two crossed glowing quads.
  late final Group fire = _fire();

  /// The light of a shot, which lights the yard around for a moment.
  final PointLight flash = PointLight(0xffc070, 0, 12, 2);

  final math.Random _random = math.Random(17);

  // How much of a shot's recoil is left, from 1 just after it to 0.
  double _recoil = 0;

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

  // Puts the revolver in the right fist: its grip through the fist along the knuckles, its barrel along the forearm.
  void _grip(Object3D arms) {
    Vector3 at(String name) => arms.getObjectByName(name)!.getWorldPosition(Vector3());

    final knuckles = [
      for (final finger in ['index', 'middle', 'ring', 'pinky']) at('f_${finger}01R'),
    ];
    final curls = [
      for (final finger in ['index', 'middle', 'ring', 'pinky']) at('f_${finger}02R'),
    ];

    // The fist's middle: between the knuckles and the curled fingers.
    final center = Vector3();

    for (final point in [...knuckles, ...curls]) {
      center.addScaledVector(point, 1 / 8);
    }

    // Up the grip runs from the little finger to the index; forward is along the forearm, square to it.
    final up = knuckles.first.clone().sub(knuckles.last).normalize();
    final forward = at('handR').sub(at('forearmR'));
    forward.addScaledVector(up, -forward.dot(up)).normalize();

    // Held by the hand's bone, so it moves with the hand.
    final back = forward.clone().negate();
    hand.add(frame);
    Matrix4()
        .copy(hand.matrixWorld)
        .invert()
        .multiply(
          Matrix4()
            ..compose(
              Vector3(),
              Quaternion().setFromRotationMatrix(Matrix4().makeBasis(Vector3().crossVectors(up, back), up, back)),
              Vector3(1, 1, 1),
            )
            ..multiply(Matrix4().makeTranslation(-handle.x, -handle.y, -handle.z))
            ..premultiply(Matrix4().makeTranslation(center.x, center.y, center.z)),
        )
        .decompose(frame.position, frame.quaternion, frame.scale);
  }

  // Turns and moves the arms so the revolver points straight ahead from [rest], held as the fist holds it.
  void _aim() {
    camera.updateMatrixWorld(true);

    // Where it should be, times the way back from where it is now, both in the camera's space.
    Matrix4()
        .makeTranslation(rest.x, rest.y, rest.z)
        .multiply(Matrix4().makeTranslation(-handle.x, -handle.y, -handle.z))
        .multiply((Matrix4().copy(camera.matrixWorld).invert().multiply(frame.matrixWorld)).invert())
        .multiply(holder.matrix)
        .decompose(holder.position, holder.quaternion, holder.scale);
    camera.updateMatrixWorld(true);
  }

  // Finds the muzzle (the front of the revolver, a little below its top), where the rounds sit in the swung-out
  // cylinder, and where the speed loader's rounds lie, all in the frame's space.
  void _measure() {
    final inverse = Matrix4().copy(frame.matrixWorld).invert();
    final body = model.getObjectByName('Revolver')! as SkinnedMesh;
    body.computeBoundingBox();
    final box = body.boundingBox!.clone()..applyMatrix4(inverse.clone().multiply(body.matrixWorld));
    muzzle.set((box.min.x + box.max.x) / 2, box.max.y - 0.022, box.min.z);

    _cylinder(0.4);
    _chambers.copy(frame.worldToLocal(Box3().setFromObject(rounds).getCenter(Vector3())));
    _carried.copy(
      frame.worldToLocal(Box3().setFromObject(loader.getObjectByName('Bullets_reload')!).getCenter(Vector3())),
    );
  }

  // Poses the cylinder and the rounds as the reload clip has them [time] seconds in: out by 0.4, the rounds thrown out
  // by its end.
  void _cylinder(double time) {
    shot.stop();
    cycle
      ..play()
      ..paused = true
      ..time = time;
    gunMixer.update(0);
    camera.updateMatrixWorld(true);
  }

  /// Fires, if it can and is loaded: the recoil, the cylinder turning, the muzzle's fire and light. Returns whether it
  /// fired; an empty revolver starts reloading instead.
  bool shoot() {
    if (!ready) {
      return false;
    }

    if (loaded == 0) {
      reload();
      return false;
    }

    loaded--;
    cycle.stop();
    shot
      ..reset()
      ..timeScale = shot.getClip().duration / interval
      ..play();
    _cooling = interval;
    _recoil = 1;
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
  }

  /// Back in hand, ready, full.
  void reset() {
    loaded = capacity;
    spare = spareRounds;
    action = Handling.ready;
    _cooling = 0;
    _cylinder(0);
    _pose(0);
  }

  /// The muzzle, in the world's space.
  Vector3 muzzleInWorld() {
    camera.updateMatrixWorld(true);
    return frame.localToWorld(muzzle.clone());
  }

  /// Moves on by [delta] seconds: the arms' idle motion, the recoil settling, a reload going on, the fire going out.
  void update(double delta) {
    mixer.update(delta);
    _cooling -= delta;
    _recoil = math.max(0, _recoil - delta * 6);

    if (action == Handling.ready) {
      gunMixer.update(delta);
      _pose(0);
    }

    if (action == Handling.reloading) {
      _time += delta;
      _pose(_time);
    }

    if (action == Handling.reloading && _time >= reloading) {
      final taken = math.min(capacity - loaded, spare);
      loaded += taken;
      spare -= taken;
      action = Handling.ready;
      _cylinder(0);
    }

    _burning -= delta;
    fire.visible = _burning > 0;
    flash.intensity = _burning > 0 ? 6 * recoil : 0;
    flash.position.copy(camera.worldToLocal(muzzleInWorld()));
  }

  // A smooth step from 0 at [from] seconds to 1 at [to].
  static double _between(double time, double from, double to) {
    final x = ((time - from) / (to - from)).clamp(0.0, 1.0);
    return x * x * (3 - 2 * x);
  }

  // Poses everything [time] seconds into a reload (0 when not reloading):
  //   0 to 0.35  the revolver tilts in, to show its left side;
  //   0.1 to 0.5  the cylinder swings out;
  //   0.5 to 1.1  the ejector throws the spent rounds out, and they fall;
  //   0.9 to 1.6  the left hand comes up with the speed loader, behind the cylinder;
  //   1.6 to 1.9  it pushes the fresh rounds in;
  //   1.9 to 2.5  it drops away, the empty loader with it;
  //   2.5 to 2.9  the cylinder swings back in;
  //   2.9 to 3.3  the revolver tilts back.
  void _pose(double time) {
    final tilt = _between(time, 0, 0.35) - _between(time, 2.9, 3.3);
    final eased = _recoil * _recoil * recoil;

    // All of it turns about the grip, where the wrist would be: a shot tips it up, a reload rolls it to show its side.
    kick.rotation.set(0.12 * eased + 0.3 * tilt, 0.25 * tilt, 0.6 * tilt);
    kick.position
      ..copy(rest)
      ..sub(rest.clone().applyEuler(kick.rotation))
      ..add(Vector3(-0.04 * tilt, 0.01 * eased + 0.02 * tilt, 0.04 * eased + 0.03 * tilt));

    if (time > 0) {
      // Out by 0.4 s of the clip in the first half second, then the rest of the clip throws the rounds out; once the
      // fresh ones are in, back to the cylinder out and loaded, then in.
      final clip = time < 1.9
          ? 0.4 * _between(time, 0.1, 0.5) + (cycle.getClip().duration - 0.4) * _between(time, 0.5, 1.1)
          : 0.4 * (1 - _between(time, 2.5, 2.9));
      _cylinder(clip);
    }

    // The spent rounds fall out of the view once thrown; the fresh ones show once in.
    rounds.visible = time < 1.1 || time >= 1.9;

    // The speed loader: from below and behind, up behind the cylinder, in, then away below; its rounds stay in.
    final up = _between(time, 0.9, 1.6) - _between(time, 1.95, 2.5);
    final inward = _between(time, 1.6, 1.9);
    loader
      ..visible = up > 0
      ..position
          .copy(_chambers)
          .sub(_carried)
          .add(Vector3(-0.12 * (1 - up), -0.32 * (1 - up), 0.09 * (1 - inward) + 0.12 * (1 - up)));
    loader.getObjectByName('Bullets_reload')!.visible = time < 1.9;

    // The left arm shows only while its hand holds the loader.
    shoulder.scale.setScalar(up > 0 ? 1 : 1e-4);
    camera.updateMatrixWorld(true);

    if (up > 0) {
      // Turned to aim the right hand, the rig leaves the left shoulder by the eyes: it goes where a left shoulder is
      // in a first-person view, below and to the left, a little behind, so the arm comes up into the view from there.
      shoulder.position.copy(shoulder.parent!.worldToLocal(camera.localToWorld(shoulderAt.clone())));
      shoulder.updateMatrixWorld(true);
      // The hand pushes the loader along the cylinder, towards the muzzle: its wrist stays behind the loader on that
      // line, and the hand points along it, closed round the loader.
      final ahead = frame.localToWorld(Vector3(0, 0, -1)).sub(frame.localToWorld(Vector3())).normalize();
      _reach(frame.localToWorld(loader.position.clone().add(_carried)).addScaledVector(ahead, -0.075));
      _point(
        left,
        left.getObjectByName('f_middle01L')!.getWorldPosition(Vector3()).sub(left.getWorldPosition(Vector3())),
        ahead,
      );
      _close();
    }
  }

  // Leads the left hand to [target], in the world's space, bending the elbow down and out (two-bone IK on the upper
  // arm and forearm).
  void _reach(Vector3 target) {
    final a = upper.getWorldPosition(Vector3());
    final b = fore.getWorldPosition(Vector3());
    final c = left.getWorldPosition(Vector3());
    final first = a.distanceTo(b);
    final second = b.distanceTo(c);
    final toward = target.clone().sub(a);
    final reach = toward.length().clamp(0.01, first + second - 0.001);
    final along = toward.normalize();

    // The elbow, in the plane of the shoulder, the hand and a point down and out to the left of the view.
    final pole = camera.localToWorld(Vector3(-0.5, -0.7, -0.2)).sub(a);
    final side = pole.addScaledVector(along, -pole.dot(along)).normalize();
    final out = (first * first - second * second + reach * reach) / (2 * reach);
    final elbow = a
        .clone()
        .addScaledVector(along, out)
        .addScaledVector(side, math.sqrt(math.max(0, first * first - out * out)));

    _point(upper, b.clone().sub(a), elbow.clone().sub(a));
    _point(fore, left.getWorldPosition(Vector3()).sub(elbow), a.clone().addScaledVector(along, reach).sub(elbow));
  }

  // Closes the left hand round the loader as the right one is closed round the grip: each left finger bone takes its
  // right twin's turn, mirrored across the body.
  void _close() {
    for (final finger in ['index', 'middle', 'ring', 'pinky', 'thumb']) {
      for (final joint in ['01', '02', '03']) {
        final prefix = finger == 'thumb' ? 'thumb' : 'f_$finger';
        final right = hand.getObjectByName('$prefix${joint}R');
        final twin = left.getObjectByName('$prefix${joint}L');

        if (right == null) {
          continue;
        }

        if (twin == null) {
          continue;
        }

        final turn = right.quaternion;
        twin.quaternion.set(turn.x, -turn.y, -turn.z, turn.w);
      }
    }

    left.updateMatrixWorld(true);
  }

  // Turns [bone] so the way it now runs, [from] in the world's space, runs along [to].
  void _point(Object3D bone, Vector3 from, Vector3 to) {
    final turn = Quaternion().setFromUnitVectors(from.normalize(), to.normalize());
    final parent = bone.parent!.getWorldQuaternion(Quaternion());
    bone.quaternion.copy(parent.clone().invert().multiply(turn).multiply(bone.getWorldQuaternion(Quaternion())));
    bone.updateMatrixWorld(true);
  }
}
