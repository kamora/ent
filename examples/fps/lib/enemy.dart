import 'dart:math' as math;

import 'package:ent_flutter/ent_flutter.dart';

import 'collision.dart';
import 'walker.dart';

/// What a creature is doing.
enum Mood { watching, roaming, screaming, hunting, lunging, flinching, falling, gone }

/// An animation a creature plays for one of its moods: its [clip] by name, at [pace] (0 holds its first frame), once
/// or looping.
class Motion {
  const Motion(this.clip, {this.pace = 1, this.once = false});

  final String clip;
  final double pace;
  final bool once;
}

/// What sort of creature it is: its animations for each mood, how fast it walks and hunts, how long it screams and
/// lunges (null: as long as the animation), when in a lunge it springs forward and bites, and its lunge's spring.
class Kind {
  const Kind({
    required this.watch,
    required this.walk,
    required this.run,
    required this.scream,
    required this.lunge,
    required this.slam,
    this.fall,
    required this.walking,
    required this.running,
    this.screaming,
    this.lunging,
    this.springs = (0.3, 0.65),
    this.spring = 2.5,
    this.bites = 0.55,
    this.lies = 1.5,
    this.rises,
  });

  final Motion watch;
  final Motion walk;
  final Motion run;
  final Motion scream;
  final Motion lunge;
  final Motion slam;

  /// How it dies, if it has its own way; without one it tips over backwards.
  final Motion? fall;

  final double walking;
  final double running;
  final double? screaming;
  final double? lunging;
  final (double, double) springs;
  final double spring;
  final double bites;

  /// How many seconds it lies felled before it sinks into the ground.
  final double lies;

  /// For a death that falls through the ground: from when to when in it, in seconds, and how far, in metres, it is
  /// lifted back onto it.
  final (double, double, double)? rises;

  /// The wrappers: they run faster than the player walks.
  static const wrapper = Kind(
    watch: Motion('Idle_Watchful'),
    walk: Motion('Walk_Nervous'),
    run: Motion('Run_Frantic'),
    scream: Motion('Scream.lol', once: true),
    lunge: Motion('Attack_Lunge', once: true),
    slam: Motion('WallSlam_Recover', once: true),
    walking: 1.6,
    running: 4.8,
  );

  /// The doll, which has only a walk: it stands still, and when it sees the player it freezes a second, staring, then
  /// walks at them, faster than they walk but slower than they run; within reach it stops half a second, then grabs.
  static const doll = Kind(
    watch: Motion('Walk', pace: 0),
    walk: Motion('Walk', pace: 0.8),
    run: Motion('Walk', pace: 2.4),
    scream: Motion('Walk', pace: 0),
    lunge: Motion('Walk', pace: 0),
    slam: Motion('Walk', pace: 0),
    walking: 1.0,
    running: 5.0,
    screaming: 1.0,
    lunging: 1.0,
    spring: 0,
    bites: 0.5,
  );

  /// The ghost, a woman in white: unseen she floats, standing and drifting very slowly; when she sees the player she
  /// freezes a second, then shambles at them like a zombie, never fast: at a quarter of their walking speed, her walk
  /// slowed to match so her feet keep to the ground, and claws them within reach.
  static const ghost = Kind(
    watch: Motion('Stalking 1'),
    walk: Motion('Stalking 2'),
    run: Motion('Zombie_Walk_Fwd_Loop', pace: 0.9),
    scream: Motion('Stalking 3', once: true),
    lunge: Motion('Zombie_Scratch', once: true),
    slam: Motion('Stalking 3', pace: 2, once: true),
    walking: 0.4,
    running: 1.0,
    screaming: 1.0,
  );

  /// The scissorman, on stilts with blades for hands: it walks and runs at its clips' own stride, half as fast again
  /// and twice as fast, faster than the player walks but slower than they run, and dies its own death.
  static const scissorman = Kind(
    watch: Motion('Scissorman_Idle'),
    walk: Motion('Scissorman_Walk', pace: 1.5),
    run: Motion('Scissorman_Run', pace: 2),
    scream: Motion('Scissorman_ReactPlayer', pace: 1.5, once: true),
    lunge: Motion('Scissorman_SimplesAttack', once: true),
    slam: Motion('Scissorman_Hit', pace: 1.5, once: true),
    fall: Motion('Scissorman_Dead', once: true),
    walking: 1.6,
    running: 5.0,
    screaming: 3.25 / 1.5,
    lies: 2.2,
    rises: (0.9, 2.0, 0.6),
  );
}

/// A creature of the yard: it roams about where it started, stopping to watch, until it sees the player within [sight]
/// metres or hears a shot; then it screams and runs at them, never giving up, round what stands in its way, and lunges
/// once within reach. Its health takes three hits; a revolver round counts for all three. Its [kind] says how it
/// moves and looks doing it: a wrapper, a doll, a scissorman or the ghost.
class Enemy {
  /// A creature from [model], the creature's glTF scene, copied with its skeleton, and its [clips], standing at
  /// [at] facing [facing].
  Enemy(
    Collision collision,
    Object3D model,
    List<AnimationClip> clips,
    Vector3 at,
    double facing, {
    this.kind = Kind.wrapper,
  }) : body = Walker(collision, radius: 0.3, height: 1.75),
       figure = SkeletonUtils.clone(model) {
    holder
      ..add(figure)
      ..rotation.order = 'YXZ';
    mixer = AnimationMixer(figure);

    // Each mood its own action, on its own copy of the clip, so one clip can play at several paces.
    AnimationAction action(Motion motion) {
      final played = mixer.clipAction(clips.firstWhere((clip) => clip.name == motion.clip).clone())!
        ..timeScale = motion.pace;

      if (motion.once) {
        played
          ..setLoop(LoopOnce)
          ..clampWhenFinished = true;
      }

      return played;
    }

    watch = action(kind.watch);
    walk = action(kind.walk);
    run = action(kind.run);
    lunge = action(kind.lunge);
    scream = action(kind.scream);
    slam = action(kind.slam);
    fall = kind.fall == null ? watch : action(kind.fall!);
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

  /// What sort of creature it is.
  final Kind kind;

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
  late final AnimationAction fall;

  /// How far it sees, how far from where it started it roams, and how far a lunge reaches, in metres.
  static const sight = 40.0;
  static const range = 10.0;
  static const reach = 1.8;

  /// How many seconds after it has gone it comes back, and how far from where it started the player must be then.
  static const comeback = 20.0;
  static const away = 30.0;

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
        wish.set(math.sin(facing), 0, math.cos(facing)).multiplyScalar(kind.walking);

        // There, or as near as it gets in eight seconds.
        if (way.length() < 0.6 || _time > 8) {
          _enter(Mood.watching);
        }

      case Mood.screaming:
        _turn(delta, toward);

        if (_time > (kind.screaming ?? scream.getClip().duration)) {
          _enter(Mood.hunting);
        }

      case Mood.hunting:
        _turn(delta, toward);
        wish.set(math.sin(facing), 0, math.cos(facing)).multiplyScalar(kind.running);
        _steer(delta, wish);

        if (distance < reach) {
          _enter(Mood.lunging);
        }

      case Mood.lunging:
        _turn(delta, toward);

        // It springs forward in the middle of the lunge, and bites if the player is still within reach then.
        if (_time > kind.springs.$1 && _time < kind.springs.$2) {
          wish.set(math.sin(facing), 0, math.cos(facing)).multiplyScalar(kind.spring);
        }

        if (!_landed && _time > kind.bites && distance < reach + 0.5) {
          _landed = true;
          onBite();
        }

        if (_time > (kind.lunging ?? lunge.getClip().duration)) {
          _enter(Mood.hunting);
        }

      case Mood.flinching:
        if (_time > 0.45) {
          _enter(Mood.hunting);
        }

      case Mood.falling:
        // It dies its own death, or tips over backwards in half a second; lies a moment, then sinks into the ground.
        if (kind.fall == null) {
          holder.rotation.x = -math.min(1.0, _time / 0.5) * math.pi * 0.47;
        }

        if (kind.rises case (final from, final to, final height) when _time > from && _time < to) {
          holder.position.y += delta * height / (to - from);
        }

        if (_time > kind.lies) {
          holder.position.y -= delta * 0.4;
        }

        if (_time > 4) {
          _enter(Mood.gone);
        }

      case Mood.gone:
        // It comes back where it started a while after, once the player is not near there.
        if (_time > comeback && target.distanceTo(_start) > away) {
          reset();
        }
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

  // Twice a second, it checks it still gets somewhere: a fifth of the way its speed would take it. One that does not
  // steps round to one side, at a slant, for a moment.
  void _steer(double delta, Vector3 wish) {
    _checking -= delta;
    _dodging -= delta;

    if (_checking <= 0) {
      if (body.position.distanceTo(_was) < kind.running * 0.5 / 5 && _dodging <= 0) {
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
        _show(fall);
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
