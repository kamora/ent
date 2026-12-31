import 'dart:math' as math;

import 'package:ent/ent.dart';
import 'package:ent_behaviors/ent_behaviors.dart';
import 'package:test/test.dart';

/// An object named [name] listing [entries] as its behaviors, in a scene.
Object3D thing(Scene scene, String name, List<Object?> entries) {
  final object = Mesh(BoxGeometry(1, 1, 1))
    ..name = name
    ..userData = {behaviorsKey: entries};
  scene.add(object);
  return object;
}

/// The scene's behaviors started by the standard registry, with what it could not make.
(Game, Camera, List<Behavior>, List<String>) start(Scene scene, [Behaviors? registry]) {
  final game = Game(scene);
  final camera = PerspectiveCamera();
  final unknown = <String>[];
  final made = (registry ?? Behaviors.standard()).start(scene, game, camera, unknown: unknown);
  return (game, camera, made, unknown);
}

/// Runs [game] for [seconds] in frames of 1/60 s.
void run(Game game, double seconds) {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    game.update(1 / 60);
  }
}

void main() {
  test('spin turns by its speed about its axis, from where it stood', () {
    final scene = Scene();
    final spinner = thing(scene, 'Crate', [
      {'type': 'spin', 'speed': 0.5, 'axis': 'x'},
    ])..rotation.x = 0.3;
    final (game, _, _, _) = start(scene);
    run(game, 1);
    expect(spinner.rotation.x, closeTo(0.3 + 0.5 * 2 * math.pi * game.time, 1e-9));
    expect(spinner.rotation.y, 0);
    expect(game.time, greaterThan(0.9));
  });

  test('spin turns about y a quarter turn a second when the level gives no settings', () {
    final scene = Scene();
    final spinner = thing(scene, 'Crate', [
      {'type': 'spin'},
    ]);
    final (game, _, _, _) = start(scene);
    run(game, 1);
    expect(spinner.rotation.y, closeTo(0.25 * 2 * math.pi * game.time, 1e-9));
  });

  test('bob floats within its height, at its speed', () {
    final scene = Scene();
    final coin = thing(scene, 'Coin', [
      {'type': 'bob', 'height': 0.2, 'speed': 1},
    ])..position.y = 2;
    final (game, _, _, _) = start(scene);
    var high = -double.infinity;
    var low = double.infinity;

    for (var i = 0; i < 60; i++) {
      game.update(1 / 60);
      high = math.max(high, coin.position.y);
      low = math.min(low, coin.position.y);
    }

    expect(high, closeTo(2.2, 1e-3));
    expect(low, closeTo(1.8, 1e-3));
    expect(coin.position.y, closeTo(2 + 0.2 * math.sin(2 * math.pi * game.time), 1e-9));
  });

  test('mover reaches its offset in its time and comes back', () {
    final scene = Scene();
    final platform = thing(scene, 'Platform', [
      {
        'type': 'mover',
        'to': [2, 1, 0],
        'time': 1,
      },
    ])..position.set(1, 0, 0);
    final (game, _, _, _) = start(scene);
    run(game, 0.5);
    expect(platform.position.toArray(), [closeTo(2, 1e-9), closeTo(0.5, 1e-9), 0]);
    run(game, 0.5);
    expect(platform.position.toArray(), [closeTo(3, 1e-9), closeTo(1, 1e-9), 0]);
    run(game, 1);
    expect(platform.position.toArray(), [closeTo(1, 1e-9), closeTo(0, 1e-9), 0]);
  });

  test('mover with a time of 0 or less stands where it was', () {
    final scene = Scene();
    final still = thing(scene, 'Still', [
      {
        'type': 'mover',
        'to': [1, 0, 0],
        'time': 0,
      },
    ])..position.set(1, 2, 3);
    final back = thing(scene, 'Back', [
      {'type': 'mover', 'time': -1},
    ]);
    final (game, _, _, _) = start(scene);
    run(game, 1);
    expect(still.position.toArray(), [1, 2, 3]);
    expect(back.position.toArray(), [0, 0, 0]);
  });

  test("spawn puts the camera at the object's place and turn in the world", () {
    final scene = Scene();
    final parent = Group()..position.set(0, 1, 0);
    scene.add(parent);
    final spawn = Group()
      ..position.set(0, 1, 5)
      ..rotation.x = -0.3
      ..userData = {
        behaviorsKey: [
          {'type': 'spawn'},
        ],
      };
    parent.add(spawn);
    final (_, camera, _, _) = start(scene);
    expect(camera.position.toArray(), [0, 2, 5]);

    // Ent's matrices hold 32-bit floats, so a turn read back from one is good to about 1e-7.
    expect(camera.quaternion.angleTo(spawn.quaternion), closeTo(0, 1e-6));
  });

  test('clip plays the named clip, or the first one, on the game', () {
    final scene = Scene();
    final flag = thing(scene, 'Flag', [
      {'type': 'clip', 'clip': 'Wave'},
    ]);
    flag.animations = [
      AnimationClip('Rest', 1, [
        VectorKeyframeTrack('.scale', [0, 1], [1, 1, 1, 1, 1, 1]),
      ]),
      AnimationClip('Wave', 1, [
        VectorKeyframeTrack('.scale', [0, 1], [1, 1, 1, 3, 3, 3]),
      ]),
    ];
    final first = thing(scene, 'Banner', [
      {'type': 'clip'},
    ]);
    first.animations = [
      AnimationClip('Grow', 1, [
        VectorKeyframeTrack('.scale', [0, 1], [1, 1, 1, 2, 2, 2]),
      ]),
    ];
    final (game, _, made, _) = start(scene);
    run(game, 0.5);
    expect(game.mixers, hasLength(2));
    expect(flag.scale.x, closeTo(2, 0.05));
    expect(first.scale.x, closeTo(1.5, 0.05));
    expect([for (final b in made.whereType<ClipBehavior>()) b.action?.getClip().name], ['Wave', 'Grow']);
  });

  test('clip plays nothing on an object without that clip', () {
    final scene = Scene();
    thing(scene, 'Flag', [
      {'type': 'clip', 'clip': 'Missing'},
    ]);
    final (game, _, made, _) = start(scene);
    expect((made.single as ClipBehavior).action, isNull);
    expect(game.mixers, isEmpty);
  });

  test('the object a game starts from plays its own behaviors too', () {
    final crate = Mesh(BoxGeometry(1, 1, 1))
      ..userData = {
        behaviorsKey: [
          {'type': 'spin', 'speed': 1},
        ],
      };
    final game = Game(crate);
    final made = Behaviors.standard().start(crate, game, PerspectiveCamera());
    expect(made.single, isA<SpinBehavior>());
  });

  test('an unknown type is named, not made', () {
    final scene = Scene();
    thing(scene, 'Guard', [
      {'type': 'patrol'},
      {'type': 'spin'},
      'loose',
    ]);
    final (_, _, made, unknown) = start(scene);
    expect(made.single, isA<SpinBehavior>());
    expect(unknown, ['patrol on Guard', 'loose on Guard']);
  });

  test("a game's own type is made once added", () {
    final scene = Scene();
    final guard = thing(scene, 'Guard', [
      {'type': 'patrol', 'speed': 3},
    ]);
    final registry = Behaviors.standard()..add(BehaviorType('patrol', 'Patrol', _Patrol.new));
    final (game, _, made, unknown) = start(scene, registry);
    run(game, 1);
    expect(unknown, isEmpty);
    expect(made.single, isA<_Patrol>());
    expect(guard.position.x, closeTo(3 * game.time, 1e-9));
  });

  test("behaviors follow the game's pause and time scale, and stop with their object", () {
    final scene = Scene();
    final spinner = thing(scene, 'Crate', [
      {'type': 'spin', 'speed': 1},
    ]);
    final (game, _, _, _) = start(scene);
    run(game, 0.5);
    final turned = spinner.rotation.y;
    game.paused = true;
    run(game, 0.5);
    expect(spinner.rotation.y, turned);
    game
      ..paused = false
      ..timeScale = 0.5;
    run(game, 0.5);
    expect(spinner.rotation.y, closeTo(2 * math.pi * game.time, 1e-9));
    expect(game.time, closeTo(0.75, 0.02));
    spinner.removeFromParent();
    final left = spinner.rotation.y;
    run(game, 0.5);
    expect(spinner.rotation.y, left);
  });

  test('each standard type declares its settings and makes entries with their defaults', () {
    expect([for (final type in Behaviors.standard().types) type.name], ['spin', 'bob', 'mover', 'spawn', 'clip']);
    expect(spinBehavior.entry(), {'type': 'spin', 'speed': 0.25, 'axis': 'y'});
    expect(moverBehavior.entry(), {
      'type': 'mover',
      'to': [0.0, 1.0, 0.0],
      'time': 2.0,
    });
    expect(spawnBehavior.entry(), {'type': 'spawn'});

    // An entry's list is its own: changing it leaves the default as it was.
    (moverBehavior.entry()['to'] as List)[0] = 9.0;
    expect(moverBehavior.entry()['to'], [0.0, 1.0, 0.0]);
  });
}

// A game's own behavior: walks along x at `speed` units a second.
class _Patrol extends Behavior {
  _Patrol(super.object, super.settings);

  @override
  void start(Game game, Camera camera) {
    final speed = number('speed', 1);
    final from = game.time;
    game.everyFrame((_) => object.position.x = speed * (game.time - from), owner: object);
  }
}
