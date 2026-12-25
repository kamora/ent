import 'dart:math' as math;

import 'package:ent_flutter/ent_flutter.dart';

import 'collision.dart';
import 'walker.dart';

/// What a creature is doing.
enum Mood { watching, roaming, screaming, hunting, lunging, flinching, falling, gone }

/// A creature of the yard: it roams about where it started, stopping to watch, until it sees the player within [sight]
/// metres or hears a shot; then it screams and runs at them, never giving up, round what stands in its way, and lunges
/// once within reach. Its health takes three hits; a revolver round counts for all three.
class Enemy {
  /// A creature from [model], the creature's glTF scene, copied with its skeleton, and its [clips], standing at
  /// [at] facing [facing].
  Enemy(Collision collision, Object3D model, List<AnimationClip> clips, Vector3 at, double facing)
    : body = Walker(collision, radius: 0.3, height: 1.75),
      figure = SkeletonUtils.clone(model) {
    holder
      ..add(figure)
      ..rotation.order = 'YXZ';
    mixer = AnimationMixer(figure);
    AnimationAction action(String name) => mixer.clipAction(clips.firstWhere((clip) => clip.name == name))!;

    watch = action('Idle_Watchful');
    walk = action('Walk_Nervous');
    run = action('Run_Frantic');
    lunge = action('Attack_Lunge')
      ..setLoop(LoopOnce)
      ..clampWhenFinished = true;
    scream = action('Scream.lol')
      ..setLoop(LoopOnce)
      ..clampWhenFinished = true;
    slam = action('WallSlam_Recover')
      ..setLoop(LoopOnce)
      ..clampWhenFinished = true;
    figure.traverse((part) {
      part
        ..castShadow = true
        ..receiveShadow = true
        ..frustumCulled = false;
    });
    _start.copy(at);
    _startFacing = facing;
    reset();
  }

  final Walker body;

  /// The creature's copy of the model, and the group that stands it where its body is, turned where it faces.
  final Object3D figure;
  final Group holder = Group();

  late final AnimationMixer mixer;

  late final AnimationAction watch;
  late final AnimationAction walk;
  late final AnimationAction run;
  late final AnimationAction lunge;
  late final AnimationAction scream;
  late final AnimationAction slam;

  /// How far it sees, how far from where it started it roams, and how far a lunge reaches, in metres.
  static const sight = 40.0;
  static const range = 10.0;
  static const reach = 1.8;

  /// Its walking and running speeds, in metres a second: it runs faster than the player walks.
  static const walking = 1.6;
  static const running = 4.8;

  /// What a lunge that lands takes from the player's health.
  static const damage = 20.0;

  Mood mood = Mood.watching;

  /// The hits it can still take.
  int health = 3;

  /// Where it faces, around the vertical, in radians: 0 faces +z.
  double facing = 0;

  final Vector3 _start = Vector3();

  double _startFacing = 0;

  AnimationAction? _playing;

  // Seconds in the present mood, and until it next looks for the player.
  double _time = 0;
  double _looking = 0;

  // Whether the present lunge has landed.
  bool _landed = false;

  // Where it roams to; where it was half a second ago, to tell when it is stuck; and which way it steps round what
  // stops it, -1 or 1, and for how long yet.
  final Vector3 _goal = Vector3();
  final Vector3 _was = Vector3();
  double _checking = 0;
  double _dodge = 0;
  double _dodging = 0;

  late final math.Random _random = math.Random(_start.x.round() * 31 + _start.z.round());

  bool get alive => health > 0;

  /// Back where it started, whole, watching.
  void reset() {
    body.position.copy(_start);
    body.velocity.setScalar(0);
    facing = _startFacing;
    health = 3;
    holder
      ..visible = true
      ..rotation.set(0, facing, 0);
    _enter(Mood.watching);
    _place();
  }

  /// How far along [ray] it is, if the ray meets it: a capsule from its shins to its head.
  double? meets(Ray ray) {
    if (!alive) {
      return null;
    }

    final onRay = Vector3();
    final distance = ray.distanceSqToSegment(body.position.clone()..y += 0.3, body.position.clone()..y += 1.5, onRay);

    if (distance > 0.3 * 0.3) {
      return null;
    }

    return onRay.distanceTo(ray.origin);
  }

  /// Hears a shot: one not yet hunting screams and comes.
  void alert() {
    if (mood == Mood.watching || mood == Mood.roaming) {
      _enter(Mood.screaming);
    }
  }

  /// Takes a hit worth [damage]: it flinches, or falls once its health is gone; either way it knows where the player
  /// is now.
  void hit(int damage) {
    if (!alive) {
      return;
    }

    health = math.max(0, health - damage);

    if (health == 0) {
      _enter(Mood.falling);
      return;
    }

    _enter(Mood.flinching);
  }

  /// Moves on by [delta] seconds towards [target], the player's feet. [sees] tells whether a line from its eyes to a
  /// point is clear; [onBite] hears a lunge that lands; it keeps out of the way of the [others].
  void update(
    double delta,
    Vector3 target,
    bool Function(Vector3 from, Vector3 to) sees,
    void Function() onBite,
    List<Enemy> others,
  ) {
    _time += delta;
    mixer.update(delta);
    final toward = target.clone().sub(body.position)..y = 0;
    final distance = toward.length();
    final wish = Vector3();

    // Watching or roaming, it looks five times a second for a player within sight it has a clear line to.
    if (mood == Mood.watching || mood == Mood.roaming) {
      _looking -= delta;

      if (_looking <= 0 && distance < sight) {
        _looking = 0.2;

        if (sees(body.position.clone()..y += 1.6, target.clone()..y += 1.5)) {
          _enter(Mood.screaming);
        }
      }
    }

    switch (mood) {
      case Mood.watching:
        // It watches for two to four seconds, then sets off somewhere within its range.
        if (_time > 2 + (_start.x.abs() % 2)) {
          _goal
            ..copy(_start)
            ..x += (_random.nextDouble() * 2 - 1) * range
            ..z += (_random.nextDouble() * 2 - 1) * range;
          _enter(Mood.roaming);
        }

      case Mood.roaming:
        final way = _goal.clone().sub(body.position)..y = 0;
        _turn(delta, way);
        wish.set(math.sin(facing), 0, math.cos(facing)).multiplyScalar(walking);

        // There, or as near as it gets in eight seconds.
        if (way.length() < 0.6 || _time > 8) {
          _enter(Mood.watching);
        }

      case Mood.screaming:
        _turn(delta, toward);

        if (_time > scream.getClip().duration) {
          _enter(Mood.hunting);
        }

      case Mood.hunting:
        _turn(delta, toward);
        wish.set(math.sin(facing), 0, math.cos(facing)).multiplyScalar(running);
        _steer(delta, wish);

        if (distance < reach) {
          _enter(Mood.lunging);
        }

      case Mood.lunging:
        _turn(delta, toward);

        // It springs forward in the middle of the lunge, and bites if the player is still within reach then.
        if (_time > 0.3 && _time < 0.65) {
          wish.set(math.sin(facing), 0, math.cos(facing)).multiplyScalar(2.5);
        }

        if (!_landed && _time > 0.55 && distance < reach + 0.5) {
          _landed = true;
          onBite();
        }

        if (_time > lunge.getClip().duration) {
          _enter(Mood.hunting);
        }

      case Mood.flinching:
        if (_time > 0.45) {
          _enter(Mood.hunting);
        }

      case Mood.falling:
        // It tips over backwards in half a second, lies a moment, then sinks into the ground.
        holder.rotation.x = -math.min(1.0, _time / 0.5) * math.pi * 0.47;

        if (_time > 1.5) {
          holder.position.y -= delta * 0.4;
        }

        if (_time > 4) {
          _enter(Mood.gone);
        }

      case Mood.gone:
        break;
    }

    if (mood == Mood.falling) {
      return;
    }

    if (mood == Mood.gone) {
      return;
    }

    // It keeps a step away from the others.
    for (final other in others) {
      if (other == this) {
        continue;
      }

      if (!other.alive) {
        continue;
      }

      final away = body.position.clone().sub(other.body.position)..y = 0;

      if (away.length() < 0.9) {
        wish.addScaledVector(away.normalize(), 2);
      }
    }

    body.step(delta, wish);
    _place();
  }

  // Twice a second, it checks it still gets somewhere; one that does not steps round to one side, at a slant, for a
  // moment.
  void _steer(double delta, Vector3 wish) {
    _checking -= delta;
    _dodging -= delta;

    if (_checking <= 0) {
      if (body.position.distanceTo(_was) < 0.5 && _dodging <= 0) {
        _dodge = _random.nextBool() ? 1 : -1;
        _dodging = 0.8;
      }

      _was.copy(body.position);
      _checking = 0.5;
    }

    if (_dodging > 0) {
      wish.applyAxisAngle(Vector3(0, 1, 0), _dodge * 1.2);
    }
  }

  void _enter(Mood next) {
    mood = next;
    _time = 0;
    _landed = false;

    switch (next) {
      case Mood.watching:
        _show(watch);
      case Mood.roaming:
        _show(walk);
      case Mood.screaming:
        _show(scream);
      case Mood.hunting:
        _show(run);
        _was.copy(body.position);
        _checking = 0.5;
      case Mood.lunging:
        _show(lunge);
      case Mood.flinching:
        _show(slam);
      case Mood.falling:
        _show(watch);
      case Mood.gone:
        holder.visible = false;
    }
  }

  // Cross-fades to [action], from its start, unless it already plays.
  void _show(AnimationAction action) {
    if (_playing == action) {
      return;
    }

    action
      ..reset()
      ..play();
    _playing?.crossFadeTo(action, 0.2);
    _playing = action;
  }

  // Turns towards [toward] at up to 4 radians a second.
  void _turn(double delta, Vector3 toward) {
    if (toward.lengthSq() < 1e-6) {
      return;
    }

    var change = math.atan2(toward.x, toward.z) - facing;
    change = (change + math.pi) % (2 * math.pi) - math.pi;
    facing += change.clamp(-4 * delta, 4 * delta);
  }

  void _place() {
    holder
      ..position.copy(body.position)
      ..rotation.y = facing;
  }
}
