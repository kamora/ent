import 'dart:math' as math;

import 'package:ent_flutter/ent_flutter.dart';

/// The player's right arm, from PSX First Person Arms, holding a pistol, from Glock 19 Gen 4, in its fist. Both hang
/// from the camera, so they stay in view wherever it looks. A shot kicks them back and up, works the slide, flashes at
/// the muzzle and throws a shell out to the right.
class Weapon {
  /// Hangs [arms] (the arms' glTF scene and [clips]) from [camera] and puts [pistol] in the right hand; shells fall in
  /// [world].
  Weapon(this.camera, Object3D arms, List<AnimationClip> clips, this.pistol, this.world)
    : mixer = AnimationMixer(arms) {
    // The rig looks along +z from its "camera" bone, 1.743 m up; the camera looks along -z, so the arms turn round
    // and drop by that much.
    arms.position.set(0, -1.743, 0);
    holder
      ..rotation.y = math.pi
      ..add(arms);
    kick.add(holder);
    camera
      ..add(kick)
      ..add(flash);

    // The knife's idle pose closes the right hand into a fist, which holds a pistol's grip as it holds a knife's handle.
    mixer.clipAction(clips.firstWhere((clip) => clip.name == 'knife_idle'))!.play();
    mixer.setTime(0);
    camera.updateMatrixWorld(true);
    hand = arms.getObjectByName('handR')!;
    shoulder = arms.getObjectByName('shoulderL')!;
    slide = pistol.getObjectByName('Upper_Body')!;
    grip(arms);
    aim();

    // The pack's spare shell lies beside the pistol; copies of it are the shells shots throw out.
    shell = pistol.getObjectByName('9mm_Fired_Shell')!..visible = false;

    // The muzzle is at the front of the slide, a little below its top.
    // Measured from the skinned vertices, where its bones put them.
    final body = pistol.getObjectByName('Glock_19_Gen_4')! as SkinnedMesh;
    body.computeBoundingBox();
    final box = body.boundingBox!.clone()
      ..applyMatrix4(Matrix4().copy(pistol.matrixWorld).invert().multiply(body.matrixWorld));
    muzzle.set((box.min.x + box.max.x) / 2, box.max.y - 0.022, box.min.z);
    pistol.add(fire);
    fire
      ..position.copy(muzzle)
      ..visible = false;

    for (final object in [arms, pistol]) {
      object.traverse((part) {
        part
          ..frustumCulled = false
          ..castShadow = false
          ..receiveShadow = false;
      });
    }
  }

  final PerspectiveCamera camera;

  final Object3D pistol;

  final Object3D world;

  final AnimationMixer mixer;

  /// Moves the arms back and turns them up while a shot's recoil lasts.
  final Group kick = Group();

  /// Turns the arms round and puts the pistol where [aim] wants it.
  final Group holder = Group();

  late final Object3D hand;

  /// The left arm's root, folded away: the pistol is held in one hand.
  late final Object3D shoulder;

  /// The slide's bone, which a shot throws back.
  late final Object3D slide;

  late final Object3D shell;

  /// The middle of the pistol's grip, in the pistol's own space.
  static final Vector3 handle = Vector3(0, -0.012, 0.012);

  /// Where the pistol's grip sits in the camera's view, in metres: right of the middle, below it and ahead.
  static final Vector3 rest = Vector3(0.13, -0.15, -0.36);

  /// The muzzle, in the pistol's space.
  final Vector3 muzzle = Vector3();

  /// The muzzle's fire: two crossed glowing quads.
  late final Group fire = _fire();

  /// The light of a shot, which lights the yard around for a moment.
  final PointLight flash = PointLight(0xffc070, 0, 12, 2);

  final List<({Object3D shell, Vector3 velocity, Vector3 spin, double life})> _shells = [];

  final math.Random _random = math.Random(17);

  // How much of a shot's recoil is left, from 1 just after it to 0.
  double _recoil = 0;

  // How long the muzzle's fire still shows, in seconds.
  double _burning = 0;

  late final Vector3 _slideRest = slide.position.clone();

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

  /// Puts the pistol in the right fist: its grip through the fist along the knuckles, its barrel along the forearm.
  void grip(Object3D arms) {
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

    // Held by the hand's bone, so it moves with the hand. The pistol looks along its -z, up its +y.
    final back = forward.clone().negate();
    hand.add(pistol);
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
        .decompose(pistol.position, pistol.quaternion, pistol.scale);
  }

  /// Turns and moves the arms so the pistol points straight ahead from [rest], held as the fist holds it.
  void aim() {
    camera.updateMatrixWorld(true);

    // Where the pistol should be, times the way back from where it is now, both in the camera's space.
    Matrix4()
        .makeTranslation(rest.x, rest.y, rest.z)
        .multiply(Matrix4().makeTranslation(-handle.x, -handle.y, -handle.z))
        .multiply((Matrix4().copy(camera.matrixWorld).invert().multiply(pistol.matrixWorld)).invert())
        .multiply(holder.matrix)
        .decompose(holder.position, holder.quaternion, holder.scale);
    camera.updateMatrixWorld(true);
  }

  /// Fires: the recoil, the slide, the muzzle's fire and light, and a shell thrown out to the right.
  void shoot() {
    _recoil = 1;
    _burning = 0.05;
    fire
      ..visible = true
      ..rotation.z = _random.nextDouble() * math.pi
      ..scale.setScalar(0.8 + _random.nextDouble() * 0.5);
    camera.updateMatrixWorld(true);

    // The shell leaves the ejection port, behind the muzzle on top, and flies right, up and a little back.
    final thrown = shell.clone()..visible = true;
    pistol.localToWorld(thrown.position.set(0, muzzle.y + 0.006, muzzle.z + 0.09));
    thrown.quaternion.setFromRotationMatrix(pistol.matrixWorld);
    world.add(thrown);
    _shells.add((
      shell: thrown,
      velocity: Vector3(1.6 + _random.nextDouble(), 1.4 + _random.nextDouble(), 0.4)
        ..transformDirection(camera.matrixWorld)
        ..multiplyScalar(2.4),
      spin: Vector3(_random.nextDouble() * 30, _random.nextDouble() * 30, 20),
      life: 2,
    ));
  }

  /// The muzzle, in the world's space.
  Vector3 muzzleInWorld() {
    camera.updateMatrixWorld(true);
    return pistol.localToWorld(muzzle.clone());
  }

  /// Moves on by [delta] seconds: the arms' idle motion, the recoil settling, the fire going out, shells falling.
  void update(double delta) {
    mixer.update(delta);
    shoulder.scale.setScalar(1e-4);

    // The recoil settles in about a fifth of a second; the slide runs back and forward in the first part of it.
    _recoil = math.max(0, _recoil - delta * 6);
    final eased = _recoil * _recoil;
    kick
      ..position.set(0, 0.012 * eased, 0.05 * eased)
      ..rotation.x = 0.16 * eased;
    slide.position.copy(_slideRest);

    if (_recoil > 0.6) {
      slide.position.addScaledVector(_back(), (1 - _recoil) / 0.4);
    } else if (_recoil > 0.2) {
      slide.position.addScaledVector(_back(), (_recoil - 0.2) / 0.4);
    }

    _burning -= delta;
    fire.visible = _burning > 0;
    flash.intensity = _burning > 0 ? 6 : 0;
    flash.position.copy(camera.worldToLocal(muzzleInWorld()));

    for (var k = _shells.length - 1; k >= 0; k--) {
      final (:shell, :velocity, :spin, :life) = _shells[k];
      final left = life - delta;

      if (left <= 0) {
        world.remove(shell);
        _shells.removeAt(k);
        continue;
      }

      velocity.y -= 9.8 * delta;
      shell.position.addScaledVector(velocity, delta);
      shell.rotation.set(shell.rotation.x + spin.x * delta, shell.rotation.y + spin.y * delta, shell.rotation.z);

      // It bounces off the asphalt and comes to rest.
      if (shell.position.y < 0.005) {
        shell.position.y = 0.005;
        velocity
          ..y = velocity.y.abs() * 0.3
          ..x *= 0.5
          ..z *= 0.5;
        spin.multiplyScalar(0.5);
      }

      _shells[k] = (shell: shell, velocity: velocity, spin: spin, life: left);
    }
  }

  // The slide's full travel back, 2.2 cm along the pistol, in its bone's parent's space.
  Vector3 _back() {
    final parent = slide.parent!;
    return parent
        .worldToLocal(pistol.localToWorld(Vector3(0, 0, 0.022)))
        .sub(parent.worldToLocal(pistol.localToWorld(Vector3())));
  }
}
