part of '../ent_behaviors.dart';

/// Turns steadily: `speed` turns a second about `axis` (x, y or z), from the turn the level left it at.
class SpinBehavior extends Behavior {
  SpinBehavior(super.object, super.settings);

  @override
  void start(Game game, Camera camera) {
    final axis = text('axis', 'y');
    final speed = number('speed', 0.25) * 2 * math.pi;
    final from = game.time;
    final begin = switch (axis) {
      'x' => object.rotation.x,
      'z' => object.rotation.z,
      _ => object.rotation.y,
    };
    game.everyFrame((_) {
      final angle = begin + speed * (game.time - from);
      switch (axis) {
        case 'x':
          object.rotation.x = angle;
        case 'z':
          object.rotation.z = angle;
        default:
          object.rotation.y = angle;
      }
    }, owner: object);
  }
}

/// Floats up and down: `height` above and below the height the level left it at, `speed` times a second.
class BobBehavior extends Behavior {
  BobBehavior(super.object, super.settings);

  @override
  void start(Game game, Camera camera) {
    final height = number('height', 0.25);
    final speed = number('speed', 0.5) * 2 * math.pi;
    final from = game.time;
    final base = object.position.y;
    game.everyFrame((_) => object.position.y = base + height * math.sin(speed * (game.time - from)), owner: object);
  }
}

/// Travels by `to`, an offset from where the level left it, in `time` seconds, and back, easing at both ends. With a
/// `time` of 0 or less it stands where the level left it.
class MoverBehavior extends Behavior {
  MoverBehavior(super.object, super.settings);

  @override
  void start(Game game, Camera camera) {
    final way = vector('to', Vector3(0, 1, 0));
    final time = number('time', 2);

    if (time <= 0) {
      return;
    }

    final from = game.time;
    final home = object.position.clone();
    game.everyFrame((_) {
      final along = 0.5 - 0.5 * math.cos(math.pi * (game.time - from) / time);
      object.position.copy(home).addScaledVector(way, along);
    }, owner: object);
  }
}

/// Where the player appears: the camera takes the object's place and turn in the world when the level starts.
class SpawnBehavior extends Behavior {
  SpawnBehavior(super.object, super.settings);

  @override
  void start(Game game, Camera camera) {
    object.updateWorldMatrix(true, false);
    object.matrixWorld.decompose(camera.position, camera.quaternion, Vector3());
  }
}

/// Plays the object's animation clip named `clip`, its first when the name is empty, over and over, on the game's
/// mixers. An object without that clip plays nothing.
class ClipBehavior extends Behavior {
  ClipBehavior(super.object, super.settings);

  /// The playing clip's action, once started, or `null` when the object has no such clip.
  AnimationAction? action;

  @override
  void start(Game game, Camera camera) {
    final name = text('clip', '');
    final clips = object.animations.whereType<AnimationClip>();
    final clip = name.isEmpty ? clips.firstOrNull : AnimationClip.findByName(object.animations, name);

    if (clip == null) {
      return;
    }

    final mixer = AnimationMixer(object);
    action = mixer.clipAction(clip)?..play();
    game.mixers.add(mixer);
  }
}

/// Spin: `speed` (turns a second) and `axis`.
const spinBehavior = BehaviorType(
  'spin',
  'Spin',
  SpinBehavior.new,
  settings: [
    BehaviorSetting('speed', 'Turns a second', BehaviorSettingKind.number, 0.25),
    BehaviorSetting('axis', 'Axis', BehaviorSettingKind.axis, 'y'),
  ],
);

/// Bob: `height` and `speed` (times a second).
const bobBehavior = BehaviorType(
  'bob',
  'Bob',
  BobBehavior.new,
  settings: [
    BehaviorSetting('height', 'Height', BehaviorSettingKind.number, 0.25),
    BehaviorSetting('speed', 'Times a second', BehaviorSettingKind.number, 0.5),
  ],
);

/// Mover: `to` (an offset) and `time` (seconds one way).
const moverBehavior = BehaviorType(
  'mover',
  'Mover',
  MoverBehavior.new,
  settings: [
    BehaviorSetting('to', 'Moves by', BehaviorSettingKind.vector, [0.0, 1.0, 0.0]),
    BehaviorSetting('time', 'Seconds', BehaviorSettingKind.number, 2.0),
  ],
);

/// Spawn: no settings.
const spawnBehavior = BehaviorType('spawn', 'Spawn', SpawnBehavior.new);

/// Play clip: `clip`, a clip's name.
const clipBehavior = BehaviorType(
  'clip',
  'Play clip',
  ClipBehavior.new,
  settings: [BehaviorSetting('clip', 'Clip', BehaviorSettingKind.clip, '')],
);

/// The standard behavior types, in the order an editor lists them.
const standardBehaviors = [spinBehavior, bobBehavior, moverBehavior, spawnBehavior, clipBehavior];
