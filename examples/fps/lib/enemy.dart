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

/// A part of a creature's body a shot can hit, worth [damage] of its health: a capsule [radius] metres round the line
/// from its bone [from] to the bone [to], or, from a bone with nothing beyond it, on along that bone for [reach]
/// metres. Bones go by their names as loaded, without dots or colons.
class Part {
  const Part(this.from, this.to, this.radius, this.damage, {this.reach = 0});

  final String from;
  final String? to;
  final double radius;
  final int damage;
  final double reach;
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
    this.aims = 0,
    this.springs = (0.3, 0.65),
    this.spring = 2.5,
    this.bites = 0.55,
    this.lies = 1.5,
    this.rises,
    required this.parts,
    this.voices = const {},
    this.health = 3,
    this.sparks = false,
    this.footsteps,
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

  /// How many seconds into a lunge it holds still in its watching pose, taking aim, before its lunge plays.
  final double aims;
  final (double, double) springs;
  final double spring;
  final double bites;

  /// How many seconds it lies felled before it sinks into the ground.
  final double lies;

  /// For a death that falls through the ground: from when to when in it, in seconds, and how far, in metres, it is
  /// lifted back onto it.
  final (double, double, double)? rises;

  /// Where a shot can hit it, and what each part is worth: the head 3, the chest 2, the rest 1.
  final List<Part> parts;

  /// The sounds it makes as it starts a mood, each a file in assets/ by its name, without `.mp3`.
  final Map<Mood, String> voices;

  /// The hits it can take, as its [parts] count them.
  final int health;

  /// Whether a hit throws electric sparks rather than blood, for a body that is a machine.
  final bool sparks;

  /// Its own footsteps, walking and running alike, as a file in assets/ by its name and how many metres a second the
  /// recording goes; without them it walks with everyone's.
  final (String, double)? footsteps;

  /// The wrappers: they run faster than the player walks, and scream, strike, cry out when hurt and die aloud.
  static const wrapper = Kind(
    watch: Motion('Idle_Watchful'),
    walk: Motion('Walk_Nervous'),
    run: Motion('Run_Frantic'),
    scream: Motion('Scream.lol', once: true),
    lunge: Motion('Attack_Lunge', once: true),
    slam: Motion('WallSlam_Recover', once: true),
    walking: 1.6,
    running: 4.8,
    parts: [
      Part('head', null, 0.13, 3, reach: 0.22),
      Part('spine', 'chest', 0.18, 2),
      Part('hips', 'spine', 0.18, 1),
      Part('upper_armL', 'forearmL', 0.07, 1),
      Part('forearmL', 'handL', 0.06, 1),
      Part('upper_armR', 'forearmR', 0.07, 1),
      Part('forearmR', 'handR', 0.06, 1),
      Part('thighL', 'shinL', 0.09, 1),
      Part('shinL', 'footL', 0.07, 1),
      Part('thighR', 'shinR', 0.09, 1),
      Part('shinR', 'footR', 0.07, 1),
    ],
    voices: {
      Mood.screaming: 'wrapper_scream',
      Mood.lunging: 'wrapper_attack',
      Mood.flinching: 'wrapper_wounded',
      Mood.falling: 'wrapper_death',
    },
  );

  /// The doll, which has a walk of its own and a zombie's scratch: it stands still, and when it sees the player it
  /// freezes a second, staring, then walks at them, faster than they walk but slower than they run; within reach it
  /// stops half a second, then claws at them, the claw landing as it swings through, its cry with it. It takes twice
  /// the hits a wrapper does, and a hit throws sparks, never blood.
  static const doll = Kind(
    watch: Motion('Walk', pace: 0),
    walk: Motion('Walk', pace: 0.8),
    run: Motion('Walk', pace: 2.4),
    scream: Motion('Walk', pace: 0),
    lunge: Motion('Zombie_Scratch', once: true),
    slam: Motion('Walk', pace: 0),
    walking: 1.0,
    running: 5.0,
    screaming: 1.0,
    aims: 0.5,
    spring: 0,

    // Its half second of aim, then the scratch's claw swinging through, 0.58 seconds into it.
    bites: 0.5 + 0.58,
    parts: [
      Part('mixamorigHead', 'mixamorigHeadTop_End', 0.12, 3),
      Part('mixamorigSpine1', 'mixamorigSpine2', 0.16, 2),
      Part('mixamorigHips', 'mixamorigSpine1', 0.16, 1),
      Part('mixamorigLeftArm', 'mixamorigLeftForeArm', 0.06, 1),
      Part('mixamorigLeftForeArm', 'mixamorigLeftHand', 0.05, 1),
      Part('mixamorigRightArm', 'mixamorigRightForeArm', 0.06, 1),
      Part('mixamorigRightForeArm', 'mixamorigRightHand', 0.05, 1),
      Part('mixamorigLeftUpLeg', 'mixamorigLeftLeg', 0.08, 1),
      Part('mixamorigLeftLeg', 'mixamorigLeftFoot', 0.06, 1),
      Part('mixamorigRightUpLeg', 'mixamorigRightLeg', 0.08, 1),
      Part('mixamorigRightLeg', 'mixamorigRightFoot', 0.06, 1),
    ],
    voices: {
      Mood.screaming: 'doll_scream',
      Mood.lunging: 'doll_attack',
      Mood.flinching: 'doll_wounded',
      Mood.falling: 'doll_death',
    },
    health: 6,
    sparks: true,
  );

  /// The zombie, a woman in white, always hunched: unseen she stands swaying as a zombie does, or shuffles about very
  /// slowly on the walk she hunts with; when she sees the player she freezes a second where she stands, screaming,
  /// then shambles at them, never fast: at a quarter of their walking speed, her walk slowed to match so her feet keep
  /// to the ground, and claws them within reach. Hit, she jerks, her sway played twice as fast.
  static const zombie = Kind(
    watch: Motion('Zombie_Idle_Loop'),
    walk: Motion('Zombie_Walk_Fwd_Loop', pace: 0.9 * 0.4),
    run: Motion('Zombie_Walk_Fwd_Loop', pace: 0.9),
    scream: Motion('Zombie_Idle_Loop'),
    lunge: Motion('Zombie_Scratch', once: true),
    slam: Motion('Zombie_Idle_Loop', pace: 2, once: true),
    walking: 0.4,
    running: 1.0,
    screaming: 1.0,
    parts: [
      Part('Head', 'Head_end', 0.11, 3),
      Part('Spine2', 'Spine3', 0.15, 2),
      Part('Hips', 'Spine2', 0.15, 1),
      Part('Arm_L', 'ForeArm_L', 0.05, 1),
      Part('ForeArm_L', 'Hand_L', 0.045, 1),
      Part('Arm_R', 'ForeArm_R', 0.05, 1),
      Part('ForeArm_R', 'Hand_R', 0.045, 1),
      Part('LegUp_L', 'LegLow_L', 0.07, 1),
      Part('LegLow_L', 'Foot_L', 0.05, 1),
      Part('LegUp_R', 'LegLow_R', 0.07, 1),
      Part('LegLow_R', 'Foot_R', 0.05, 1),
    ],
    voices: {
      Mood.screaming: 'zombie_scream',
      Mood.lunging: 'zombie_attack',
      Mood.flinching: 'zombie_wounded',
      Mood.falling: 'zombie_death',
    },
  );

  /// The scissorman, on stilts with blades for hands: it walks and runs at its clips' own stride, half as fast again
  /// and twice as fast, faster than the player walks but slower than they run, and dies its own death. It rears up
  /// screaming, slashes, cries out when hurt and dies aloud, and its stilts clack a step every half second, as the
  /// shared walk's do at 1.7 metres a second.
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
    voices: {
      Mood.screaming: 'scissorman_scream',
      Mood.lunging: 'scissorman_attack',
      Mood.flinching: 'scissorman_wounded',
      Mood.falling: 'scissorman_death',
    },
    footsteps: ('scissorman_footsteps', 1.7),
    parts: [
      Part('Head', null, 0.12, 3, reach: 0.18),
      Part('Head2', null, 0.12, 3, reach: 0.18),
      Part('Chest', 'Chest2', 0.14, 2),
      Part('Torso2', 'Neck2', 0.12, 2),
      Part('Torso', 'Chest', 0.15, 1),
      Part('Arm_R', 'Forearm_R', 0.05, 1),
      Part('Forearm_R', 'Scissorhand_R', 0.05, 1),
      Part('Arm_L', 'Forearm_L', 0.05, 1),
      Part('Forearm_L', 'Scissorhand_L', 0.05, 1),
      Part('Thigh_L', 'Shin_L', 0.07, 1),
      Part('Shin_L', 'Foot_L', 0.04, 1),
      Part('Thigh_R', 'Shin_R', 0.07, 1),
      Part('Shin_R', 'Foot_R', 0.04, 1),
    ],
  );
}

/// A creature of the yard: it roams about where it started, stopping to watch, until it sees the player within [sight]
/// metres or hears a shot; then it screams and runs at them, never giving up, round what stands in its way, and lunges
/// once within reach. Its health takes three hits, a doll's six: a round in the head counts for three, in the chest
/// for two, and anywhere else for one. Its [kind] says how it moves and looks doing it: a wrapper, a doll, a
/// scissorman or the zombie.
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

  /// Hears each mood it starts, a lunge that takes aim first as it strikes: where its [Kind.voices] are played.
  void Function(Mood mood)? onMood;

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

  /// How deep two of a creature's parts may overlap, in metres, where a shot is taken to hit the one it passes nearer
  /// the middle of.
  static const overlap = 0.05;

  /// What a lunge that lands takes from the player's health.
  static const damage = 20.0;

  Mood mood = Mood.watching;

  /// The hits it can still take.
  late int health = kind.health;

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
    health = kind.health;
    holder
      ..visible = true
      ..rotation.set(0, facing, 0);
    _enter(Mood.watching);
    _place();
  }

  /// Where [ray] first meets it, if it does: how far along, and what the part it meets there is worth.
  (double, int)? meets(Ray ray) {
    if (!alive) {
      return null;
    }

    holder.updateMatrixWorld(true);
    final met = <(double, double, int)>[];

    for (final part in kind.parts) {
      final (start, end) = _ends(part);
      final onRay = Vector3();
      final distance = math.max(0.0, ray.distanceSqToSegment(start, end, onRay));
      if (distance > part.radius * part.radius) {
        continue;
      }

      // Where the ray enters the capsule, a little before its closest point to the capsule's line, and how near that
      // line it passes, as a share of the capsule's radius.
      met.add((
        onRay.distanceTo(ray.origin) - math.sqrt(part.radius * part.radius - distance),
        math.sqrt(distance) / part.radius,
        part.damage,
      ));
    }

    if (met.isEmpty) {
      return null;
    }

    // Parts overlap where they join: of those the ray enters within [overlap] of the first, the one it passes through
    // nearest the middle takes the hit.
    final first = met.map((hit) => hit.$1).reduce(math.min);
    final (along, _, damage) = met
        .where((hit) => hit.$1 < first + overlap)
        .reduce((best, hit) => hit.$2 < best.$2 ? hit : best);
    return (along, damage);
  }

  /// The middle of [part], one of its [Kind.parts], where it is now.
  Vector3 centre(Part part) {
    holder.updateMatrixWorld(true);
    final (start, end) = _ends(part);
    return start.add(end).multiplyScalar(0.5);
  }

  // The two ends of [part]'s line in the world.
  (Vector3, Vector3) _ends(Part part) {
    final from = figure.getObjectByName(part.from)!;
    final start = from.getWorldPosition(Vector3());
    if (part.to case final to?) {
      return (start, figure.getObjectByName(to)!.getWorldPosition(Vector3()));
    }

    final way = start.clone().sub(from.parent!.getWorldPosition(Vector3())).normalize();
    return (start, start.clone().addScaledVector(way, part.reach));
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

        // Its aim taken, it strikes, and calls out as it does.
        if (_time > kind.aims && _playing != lunge) {
          _show(lunge);
          onMood?.call(Mood.lunging);
        }

        if (_time > (kind.lunging ?? kind.aims + lunge.getClip().duration)) {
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

    // One that takes aim before its lunge calls out as it strikes, not as it stops.
    if (next != Mood.lunging || kind.aims == 0) {
      onMood?.call(next);
    }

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
        _show(kind.aims > 0 ? watch : lunge);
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
