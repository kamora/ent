import 'dart:convert';
import 'dart:math' as math;

import 'package:ent_audio/ent_audio.dart';
import 'package:ent_flutter/ent_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:fps/enemy.dart';
import 'package:fps/main.dart';
import 'package:fps/player.dart';
import 'package:fps/steps.dart';
import 'package:fps/weapon.dart';
import 'package:integration_test/integration_test.dart';

import 'frames.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late Level level;

  setUpAll(() async {
    final renderer = await FlutterGpuRenderer.create(antialias: true);
    renderer
      ..recorded = {}
      ..setSize(1280, 800);
    level = await Level.load(renderer);
    level.camera
      ..aspect = 1.6
      ..updateProjectionMatrix();
    level.playing = true;
  });

  setUp(() {
    level.game.input.reset();
    level.restart();
  });

  // One frame of the game, as Game.frame runs it: the level, then the input forgets what was just pressed.
  void step() {
    level.frame(1 / 60);
    level.game.input.endFrame();
  }

  // Turns the player to aim at [to].
  void aim(Vector3 to) {
    final from = level.player.eye;
    level.player
      ..yaw = math.atan2(-(to.x - from.x), -(to.z - from.z))
      ..pitch = math.atan2(to.y - from.y, Vector2(to.x - from.x, to.z - from.z).length());
    level.player.look(0, 0);
  }

  // Turns the player to aim at [enemy]'s head, the nearer one if it has two.
  void face(Enemy enemy) {
    final eye = level.player.eye;
    final heads = [for (final part in enemy.kind.parts.where((part) => part.damage == 3)) enemy.centre(part)];
    aim(heads.reduce((near, head) => head.distanceTo(eye) < near.distanceTo(eye) ? head : near));
  }

  // Where [name], a part of the arms and revolver, is in the camera's space.
  Vector3 part(String name) {
    level.camera.updateMatrixWorld(true);
    return level.camera.worldToLocal(level.weapon.model.getObjectByName(name)!.getWorldPosition(Vector3()));
  }

  // Runs the game for [seconds] at 60 frames a second with [keys] held.
  void hold(double seconds, List<String> keys) {
    for (final key in keys) {
      level.game.input.press(key);
    }

    for (var k = 0; k < (seconds * 60).round(); k++) {
      step();
    }

    for (final key in keys) {
      level.game.input.release(key);
    }
  }

  testWidgets('every pipe piece stands on the ground, none hangs in the air', (tester) async {
    final pipes = level.yard.getObjectByName('Pipes')!;
    level.yard.updateMatrixWorld(true);

    for (final piece in pipes.children) {
      final box = Box3().setFromObject(piece);
      expect(box.min.y, lessThan(0.1), reason: '${piece.name} starts ${box.min.y.toStringAsFixed(2)} m up');
    }

    expect(pipes.children, isNotEmpty);
  });

  testWidgets('nobody walks out: from anywhere along the wall round it all, running and jumping outwards', (
    tester,
  ) async {
    final out = <String>[];

    // Lines every half metre, straight out towards each side of the wall, from the yard and from the open ground behind
    // the warehouses, with the player facing out, for 6 seconds each.
    for (final (side, from, to, start, yaw) in [
      ('east', -39.0, 40.0, (double z) => Vector3(28, 0, z), -math.pi / 2),
      ('east behind', -39.0, -2.5, (double z) => Vector3(55, 0, z), -math.pi / 2),
      ('east past', 34.0, 40.0, (double z) => Vector3(55, 0, z), -math.pi / 2),
      ('west', -39.0, 40.0, (double z) => Vector3(-28, 0, z), math.pi / 2),
      ('north', -31.0, 31.0, (double x) => Vector3(x, 0, -36), 0.0),
      ('north behind', -8.0, 31.0, (double x) => Vector3(x, 0, -72), 0.0),
      ('south', -31.0, 62.0, (double x) => Vector3(x, 0, 37), math.pi),
    ]) {
      for (var along = from; along <= to; along += 0.5) {
        level.player.place(start(along), yaw);

        for (var k = 0; k < 360; k++) {
          level.player.step(1 / 60, 1, 0, jump: k % 40 == 0, running: true);
        }

        final at = level.player.position;
        if (at.x < -33.4 || at.x > 64 || at.z < -78.9 || at.z > 42.1) {
          out.add('$side ${along.toStringAsFixed(1)} to ${at.x.toStringAsFixed(0)},${at.z.toStringAsFixed(0)}');
        }
      }
    }

    debugPrint('walked out at: $out');
    expect(out, isEmpty);
  });

  testWidgets('every building stands wholly inside the wall, clear of it', (tester) async {
    level.yard.updateMatrixWorld(true);
    final pieces = level.yard.children;
    final walls = [
      for (final piece in pieces)
        if (piece.name == 'Wall' || piece.name == 'Wall_column') Box3().setFromObject(piece),
    ];
    final buildings = [
      for (final piece in pieces)
        if (piece.name.startsWith('Building') || piece.name == 'Cooling_tower')
          (piece.name, Box3().setFromObject(piece)),
    ];
    final inside = Box3(Vector3(-32.8, -1, -78.3), Vector3(63.4, 100, 41.5));
    final touching = <String>[];

    for (final (name, box) in buildings) {
      if (!inside.containsBox(box)) {
        touching.add('$name outside');
      }

      if (walls.any((wall) => wall.intersectsBox(box))) {
        touching.add('$name against the wall');
      }
    }

    expect(buildings, hasLength(11));
    expect(touching, isEmpty);
  });

  testWidgets('every sound file decodes, and the ambience tracks last as long as the crossfade counts on', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final context = level.sounds!.listener.context as NativeAudioContext;

      for (final (name, length) in Level.tracks) {
        final data = await rootBundle.load('assets/$name.mp3');
        final buffer = await context.decodeAudioData(data.buffer.asUint8List(data.offsetInBytes).buffer);
        debugPrint('$name lasts ${buffer.duration.toStringAsFixed(3)} s');
        expect(buffer.duration, closeTo(length, 0.01));
      }

      for (final name in Level.startles) {
        final data = await rootBundle.load('assets/$name.mp3');
        expect(context.createStreamSource(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes)), isNotNull);
      }
    });
  });

  testWidgets('the player steps walking or running only on the ground while playing, a hunting wrapper runs', (
    tester,
  ) async {
    final steps = level.steps!;
    level.player.place(Vector3(0, 0, 30), 0);
    hold(0.5, []);
    expect(steps.playing, isNull, reason: 'standing');
    hold(0.5, ['KeyW']);
    expect(steps.playing, steps.walking, reason: 'walking');
    hold(0.5, ['KeyW', 'ShiftLeft']);
    expect(steps.playing, steps.running, reason: 'running');
    hold(0.1, ['KeyW', 'Space']);
    expect(steps.playing, isNull, reason: 'in the air');
    hold(1, ['KeyW']);
    expect(steps.playing, steps.walking, reason: 'walking again');
    level.playing = false;
    hold(0.2, []);
    expect(steps.playing, isNull, reason: 'paused mid-stride');
    level.playing = true;

    // A wrapper that has seen the player runs at them, and its steps go with it until it falls.
    final wrapper = level.enemies.firstWhere((enemy) => enemy.kind == Kind.wrapper);
    final own = level.enemySteps.first;
    wrapper.body.position.set(-16, 0, 32);
    level.player.place(Vector3(6, 0, 32), 0);
    hold(3, []);
    expect(wrapper.mood, Mood.hunting);
    expect(own.playing, own.running, reason: 'hunting');
    face(wrapper);
    expect(level.shoot(), isNotNull);
    expect(wrapper.mood, Mood.falling);
    hold(0.1, []);
    expect(own.playing, isNull, reason: 'felled');
  });

  testWidgets('the player cries out when hurt, and hears their heart from a fifth wounded, louder as the wounds grow', (
    tester,
  ) async {
    final heartbeat = level.heartbeat!;

    // Every creature felled, for the 20 seconds before they come back, so none comes for the player.
    for (final enemy in level.enemies) {
      enemy.hit(enemy.health);
    }

    level.player.place(Vector3(58, 0, -70), math.pi / 2);
    hold(1, []);
    expect(heartbeat.sound.isPlaying, isFalse, reason: 'unhurt');
    level.bitten();
    expect(level.hurt!.isPlaying, isTrue, reason: 'a lunge landed');
    expect(level.health.value, 80);
    hold(0.1, []);
    expect(heartbeat.sound.isPlaying, isTrue, reason: 'a fifth wounded');
    expect(heartbeat.volume, closeTo(Heartbeat.quiet, 0.01));

    // Wounded more, it grows louder over a second or so, not at once.
    level.health.value = 40;
    hold(0.1, []);
    expect(heartbeat.volume, greaterThan(Heartbeat.quiet + 0.05));
    expect(heartbeat.volume, lessThan(0.6));
    hold(3, []);
    expect(heartbeat.volume, closeTo(Heartbeat.quiet + (1 - Heartbeat.quiet) * (0.6 - 0.2) / 0.7, 0.02));
    level.health.value = 5;
    hold(3, []);
    expect(heartbeat.volume, closeTo(1, 0.02), reason: 'past nine tenths wounded');

    // Paused it stops, and beats again on playing; dead, or whole again, it stops.
    level.playing = false;
    hold(0.1, []);
    expect(heartbeat.sound.isPlaying, isFalse, reason: 'paused');
    level.playing = true;
    hold(0.1, []);
    expect(heartbeat.sound.isPlaying, isTrue, reason: 'playing again');
    level.health.value = 0;
    hold(0.1, []);
    expect(heartbeat.sound.isPlaying, isFalse, reason: 'dead');
    level.restart();
    hold(0.1, []);
    expect(heartbeat.sound.isPlaying, isFalse, reason: 'whole again');
  });

  testWidgets('the player breathes slowly, pants while running, and holds still with the game', (tester) async {
    final breathing = level.breathing!;

    // Every creature felled, for the 20 seconds before they come back, so none comes for the player.
    for (final enemy in level.enemies) {
      enemy.hit(enemy.health);
    }

    level.player.place(Vector3(58, 0, -70), math.pi / 2);
    final before = breathing.breaths;
    hold(15, []);
    expect(breathing.breaths - before, isIn([4, 5]), reason: 'a slow breath every ${Breathing.every} s');
    expect(breathing.isPanting, isFalse);
    hold(1, ['KeyW', 'ShiftLeft']);
    expect(breathing.isPanting, isTrue, reason: 'running');
    hold(0.5, ['KeyW']);
    expect(breathing.isPanting, isFalse, reason: 'walking again');
    final walked = breathing.breaths;
    hold(1.2, ['KeyW']);
    expect(breathing.breaths, walked + 1, reason: 'a breath a second after running');
    level.playing = false;
    final paused = breathing.breaths;
    hold(7, []);
    expect(breathing.breaths, paused, reason: 'paused');
    level.playing = true;
    expect(level.health.value, 100);
  });

  testWidgets('it stands on the asphalt', (tester) async {
    level.player.place(Vector3(0, 1, 30), 0);
    hold(1, []);
    expect(level.player.grounded, isTrue);
    expect(level.player.position.y, closeTo(0, 0.05));
  });

  testWidgets('a warehouse stops it', (tester) async {
    level.player.place(Vector3(20, 0, -8), -math.pi / 2);
    hold(5, ['KeyW']);
    debugPrint('at warehouse ${level.player.position.toArray()}');
    expect(level.player.position.x, inInclusiveRange(30, 33));
  });

  testWidgets('the wall round it stops it', (tester) async {
    level.player.place(Vector3(-10, 0, 30), math.pi);
    hold(4, ['KeyW']);
    debugPrint('at the wall ${level.player.position.toArray()}');
    expect(level.player.position.z, inInclusiveRange(40, 41.3));
  });

  testWidgets('it jumps and lands', (tester) async {
    level.player.place(Vector3(0, 0, 30), 0);
    hold(0.5, []);
    level.game.input.press('Space');
    var top = 0.0;

    for (var k = 0; k < 90; k++) {
      step();
      top = math.max(top, level.player.position.y);
    }

    level.game.input.release('Space');
    hold(0.5, []);
    debugPrint('jump top $top');
    expect(top, inInclusiveRange(0.6, 1));
    expect(level.player.position.y, closeTo(0, 0.05));
  });

  testWidgets('a shot hits the warehouse ahead and marks it', (tester) async {
    level.player.place(Vector3(20, 0, -8), -math.pi / 2);
    hold(0.2, []);
    final marks = level.impacts.children.length;
    final hit = level.shoot();
    debugPrint('hit ${hit?.toArray()}');
    expect(hit, isNotNull);
    expect(hit!.x, inInclusiveRange(31, 34));
    expect(level.impacts.children.length, greaterThan(marks));
    expect(level.weapon.fire.visible, isTrue);
    hold(0.5, []);
    expect(level.weapon.fire.visible, isFalse);
  });

  testWidgets('a shot into the sky hits nothing', (tester) async {
    level.player.place(Vector3(0, 0, 30), 0);
    level.player.look(0, -1000);
    expect(level.shoot(), isNull);
  });

  testWidgets('every creature screams as it sees the player, strikes, cries out when hurt, and dies aloud', (
    tester,
  ) async {
    final sounds = level.sounds!;

    // Each with where the player stands to be seen: in the open, clear of the yard's pieces.
    for (final (kind, name, away) in [
      (Kind.wrapper, 'wrapper', Vector3(0, 0, 8)),
      (Kind.doll, 'doll', Vector3(0, 0, 8)),
      (Kind.scissorman, 'scissorman', Vector3(14, 0, 0)),
      (Kind.zombie, 'zombie', Vector3(0, 0, 5)),
    ]) {
      level.restart();
      final enemy = level.enemies.firstWhere((each) => each.kind == kind);

      // The voice it is saying now, by its name, from among the sounds on it.
      String? saying() {
        for (final sound in enemy.holder.children.whereType<PositionalSound>()) {
          for (final voice in kind.voices.values) {
            if (sound.isPlaying && sound.buffer == sounds.voices[voice]) {
              return voice;
            }
          }
        }

        return null;
      }

      level.player.place(enemy.body.position.clone().add(away), 0);
      hold(0.5, []);
      expect(enemy.mood, Mood.screaming, reason: name);
      expect(saying(), '${name}_scream');

      // The zombie comes slowly: up to half a minute.
      for (var k = 0; k < 60 * 30 && enemy.mood != Mood.lunging; k++) {
        step();
      }

      expect(enemy.mood, Mood.lunging, reason: name);

      // A doll calls out as it strikes, after its half second of aim, not as it stops.
      if (kind.aims > 0) {
        hold(kind.aims / 2, []);
        expect(saying(), isNot('${name}_attack'), reason: name);
        hold(kind.aims / 2 + 0.05, []);
      }

      expect(saying(), '${name}_attack');
      level.restart();
      level.player.place(enemy.body.position.clone()..z += 6, 0);
      hold(0.05, []);
      // A lower leg, its last part, which nothing stands before: a zombie's hunched head can come in front of her chest.
      expect(kind.parts.last.damage, 1);
      aim(enemy.centre(kind.parts.last));
      expect(level.shoot(), isNotNull, reason: name);
      expect(enemy.mood, Mood.flinching, reason: name);
      expect(saying(), '${name}_wounded');

      // Rounds in the head until it falls: one for a wrapper, two for a doll.
      while (enemy.alive) {
        hold(Weapon.interval + 0.05, []);
        face(enemy);
        expect(level.shoot(), isNotNull, reason: name);
      }

      expect(enemy.mood, Mood.falling, reason: name);
      expect(saying(), '${name}_death');
    }
  });

  testWidgets(
    'five zombies stand about the map, two inside buildings, none in sight of the start, swaying as zombies',
    (tester) async {
      final zombies = level.enemies.where((enemy) => enemy.kind == Kind.zombie).toList();
      expect(zombies, hasLength(5));
      final start = level.player.position.clone()..y = 1.5;
      var roofed = 0;

      for (final zombie in zombies) {
        final eyes = zombie.body.position.clone()..y = 1.5;
        final seen = level.clear(eyes, start) && eyes.distanceTo(start) < Enemy.sight;
        expect(seen, isFalse, reason: 'a zombie at ${zombie.body.position.x}, ${zombie.body.position.z}');
        if (!level.clear(eyes, eyes.clone()..y = 30)) {
          roofed++;
        }

        expect(zombie.mood, Mood.watching);
        expect(zombie.watch.getClip().name, 'Zombie_Idle_Loop');
        expect(zombie.watch.isRunning(), isTrue);
      }

      expect(roofed, 2);
    },
  );

  testWidgets('every creature walks on footsteps as it roams, the zombie at her drift too', (tester) async {
    // Far out past the asphalt, beyond any creature's sight, so each roams about where it started.
    level.player.place(Vector3(0, 0, 140), 0);
    final heard = List.filled(level.enemies.length, false);

    for (var k = 0; k < 60 * 12; k++) {
      step();
      for (final (n, steps) in level.enemySteps.indexed) {
        if (steps.playing != null) {
          heard[n] = true;
        }
      }
    }

    for (final (n, enemy) in level.enemies.indexed) {
      expect(heard[n], isTrue, reason: 'creature $n, ${enemy.kind == Kind.zombie ? 'the zombie' : 'not the zombie'}');
    }
  });

  testWidgets('the scissorman walks and runs on his own clacking stilts, a wrapper on everyone\'s steps', (
    tester,
  ) async {
    final sounds = level.sounds!;
    final scissorman = level.enemies.indexWhere((enemy) => enemy.kind == Kind.scissorman);
    final wrapper = level.enemies.indexWhere((enemy) => enemy.kind == Kind.wrapper);
    level.player.place(level.enemies[scissorman].body.position.clone()..x += 14, 0);

    for (var k = 0; k < 300 && level.enemies[scissorman].mood != Mood.hunting; k++) {
      step();
    }

    hold(0.5, []);
    expect(level.enemySteps[scissorman].playing, sounds.voices['scissorman_footsteps']);
    level.restart();
    level.player.place(level.enemies[wrapper].body.position.clone()..z += 10, 0);
    hold(2, []);
    expect(level.enemySteps[wrapper].playing, isIn([sounds.walking, sounds.running]));
  });

  testWidgets('a wrapper that sees the player screams, then comes', (tester) async {
    final wrapper = level.enemies.firstWhere((enemy) => enemy.kind == Kind.wrapper);
    level.player.place(Vector3(-18, 0, 14), 0);
    hold(0.5, []);
    expect(wrapper.mood, Mood.screaming);
    final start = wrapper.body.position.distanceTo(level.player.position);
    hold(3, []);
    expect(wrapper.mood, isIn([Mood.hunting, Mood.lunging]));
    expect(wrapper.body.position.distanceTo(level.player.position), lessThan(start - 1));
  });

  testWidgets('a doll that sees the player freezes a moment, staring, then walks at them, slower than they run', (
    tester,
  ) async {
    final doll = level.enemies.firstWhere((enemy) => enemy.kind == Kind.doll);
    level.player.place(doll.body.position.clone()..x += 12, 0);
    hold(0.5, []);
    expect(doll.mood, Mood.screaming);
    final start = doll.body.position.clone();
    hold(0.4, []);
    expect(doll.body.position.distanceTo(start), lessThan(0.05));
    hold(0.8, []);
    expect(doll.mood, Mood.hunting);
    final from = doll.body.position.clone();
    hold(0.5, []);
    final speed = doll.body.position.distanceTo(from) / 0.5;
    debugPrint('the doll comes at ${speed.toStringAsFixed(1)} m/s');
    expect(speed, greaterThan(Player.walk));
    expect(speed, lessThan(Player.run));
  });

  testWidgets('a doll within reach holds still half a second, then claws, the claw landing as it swings through', (
    tester,
  ) async {
    final doll = level.enemies.firstWhere((enemy) => enemy.kind == Kind.doll);
    level.player.place(doll.body.position.clone()..x += 4, 0);

    for (var k = 0; k < 600 && doll.mood != Mood.lunging; k++) {
      step();
    }

    expect(doll.mood, Mood.lunging);
    final before = level.health.value;
    final arm = doll.figure.getObjectByName('mixamorigRightForeArm')!;

    // Still once the walk has faded into the pose, a fifth of a second in, until the scratch.
    hold(0.25, []);
    final held = arm.quaternion.clone();
    hold(0.2, []);
    expect(arm.quaternion.angleTo(held), lessThan(1e-4));
    expect(doll.lunge.isRunning(), isFalse);
    hold(0.35, []);
    expect(doll.lunge.isRunning(), isTrue);
    expect(level.health.value, before);
    hold(0.4, []);
    expect(level.health.value, lessThan(before));
  });

  testWidgets('a doll grabs once within reach, and two rounds in the head fell it, twice a wrapper\'s', (tester) async {
    final doll = level.enemies.firstWhere((enemy) => enemy.kind == Kind.doll);
    level.player.place(doll.body.position.clone()..x += 4, 0);
    final before = level.health.value;
    hold(3, []);
    expect(level.health.value, lessThan(before));
    expect(Kind.doll.health, Kind.wrapper.health * 2);
    face(doll);
    hold(0.6, []);
    face(doll);
    expect(level.shoot(), isNotNull);
    expect(doll.health, 3);
    expect(doll.mood, Mood.flinching);
    hold(Weapon.interval + 0.05, []);
    face(doll);
    expect(level.shoot(), isNotNull);
    expect(doll.mood, Mood.falling);
  });

  testWidgets('a round in a doll throws electric sparks and no blood, one in a wrapper blood and no sparks', (
    tester,
  ) async {
    // The sparks in the air now, the impacts' meshes that glow, and the blood, their dark red grains.
    int sparks() => level.impacts.children
        .whereType<Mesh>()
        .where((mesh) => (mesh.material as Material).blending == AdditiveBlending)
        .length;
    int blood() => level.impacts.children
        .whereType<Mesh>()
        .where((mesh) => (mesh.material as MeshBasicMaterial).color.getHex() == 0x5a0d0a)
        .length;

    for (final (kind, worth, machine) in [(Kind.doll, 2, true), (Kind.doll, 3, true), (Kind.wrapper, 2, false)]) {
      level.restart();
      hold(1, []);
      final enemy = level.enemies.firstWhere((each) => each.kind == kind);

      // A doll near its end, so the round in the head fells it.
      if (worth == 3) {
        enemy.health = 3;
      }

      level.player.place(enemy.body.position.clone()..z += 6, 0);
      hold(0.05, []);
      aim(enemy.centre(kind.parts.firstWhere((part) => part.damage == worth)));
      expect(level.shoot(), isNotNull);
      final reason = '${kind.parts.first.from}, a round worth $worth';
      expect(sparks() > 0, machine, reason: reason);
      expect(blood() > 0, !machine, reason: reason);
      hold(1, []);
      expect(sparks(), 0);
    }
  });

  testWidgets(
    'a scissorman that sees the player rears up, then runs at them, faster than they walk, slower than they run',
    (tester) async {
      final scissorman = level.enemies.firstWhere((enemy) => enemy.kind == Kind.scissorman);
      level.player.place(scissorman.body.position.clone()..x += 14, 0);
      hold(0.5, []);
      expect(scissorman.mood, Mood.screaming);
      hold(2.0, []);
      expect(scissorman.mood, Mood.hunting);
      final from = scissorman.body.position.clone();
      hold(0.5, []);
      final speed = scissorman.body.position.distanceTo(from) / 0.5;
      debugPrint('the scissorman comes at ${speed.toStringAsFixed(1)} m/s');
      expect(speed, greaterThan(Player.walk));
      expect(speed, lessThan(Player.run));
    },
  );

  testWidgets('a scissorman slashes within reach, and one revolver round fells it in its own death, not tipped over', (
    tester,
  ) async {
    final scissorman = level.enemies.firstWhere((enemy) => enemy.kind == Kind.scissorman);
    level.player.place(scissorman.body.position.clone()..x += 4, 0);
    final before = level.health.value;
    hold(5, []);
    expect(level.health.value, lessThan(before));
    face(scissorman);
    expect(level.shoot(), isNotNull);
    expect(scissorman.mood, Mood.falling);
    hold(0.6, []);
    expect(scissorman.fall.isRunning(), isTrue);
    expect(scissorman.holder.rotation.x, 0);

    // Dead, before it sinks, it lies on the ground: not under it, as its pack's death leaves it, nor above it.
    hold(1.5, []);
    expect(scissorman.mood, Mood.falling);
    final mesh = scissorman.figure.getObjectsByProperty('type', 'SkinnedMesh').single as SkinnedMesh;
    scissorman.holder.updateMatrixWorld(true);
    mesh
      ..skeleton!.update()
      ..computeBoundingBox();
    final lying = mesh.boundingBox!.clone().applyMatrix4(mesh.matrixWorld);
    debugPrint(
      'the dead scissorman lies from ${lying.min.y.toStringAsFixed(2)} to ${lying.max.y.toStringAsFixed(2)} m',
    );
    expect(lying.min.y, closeTo(0, 0.15));
    expect(lying.max.y, greaterThan(0.4));
  });

  testWidgets('a zombie that sees the player freezes a second, then shambles at them slowly, and one round fells her', (
    tester,
  ) async {
    final zombie = level.enemies.firstWhere((enemy) => enemy.kind == Kind.zombie);
    level.player.place(zombie.body.position.clone()..z += 16, 0);
    hold(0.5, []);
    expect(zombie.mood, Mood.screaming);
    final start = zombie.body.position.clone();
    hold(0.4, []);
    expect(zombie.body.position.distanceTo(start), lessThan(0.05));
    hold(0.4, []);
    expect(zombie.mood, Mood.hunting);
    final from = zombie.body.position.clone();
    hold(0.5, []);
    final speed = zombie.body.position.distanceTo(from) / 0.5;
    debugPrint('the zombie comes at ${speed.toStringAsFixed(1)} m/s');
    expect(speed, greaterThan(Player.walk / 8));
    expect(speed, lessThan(Player.walk / 3));
    face(zombie);
    expect(level.shoot(), isNotNull);
    expect(zombie.mood, Mood.falling);
  });

  testWidgets('a zombie stays hunched as she stands, shuffles about, screams and flinches, as low as she hunts', (
    tester,
  ) async {
    final zombie = level.enemies.firstWhere((enemy) => enemy.kind == Kind.zombie);
    final head = zombie.figure.getObjectByName('Head')!;
    final heights = <Mood, List<double>>{};

    // How high her head stands above her feet, frame by frame in each mood.
    void measure(double seconds) {
      for (var k = 0; k < seconds * 60; k++) {
        step();
        heights.putIfAbsent(zombie.mood, () => []).add(head.getWorldPosition(Vector3()).y - zombie.body.position.y);
      }
    }

    // The middle height of a mood, past the cross-fades into it.
    double middle(Mood mood) => (heights[mood]!..sort())[heights[mood]!.length ~/ 2];

    // Far beyond her sight, she stands and shuffles about where she started.
    level.player.place(Vector3(0, 0, 140), 0);
    measure(12);
    level.player.place(zombie.body.position.clone()..z += 16, 0);
    measure(2.5);

    // A round in a lower leg, which nothing stands before, makes her flinch.
    aim(zombie.centre(Kind.zombie.parts.last));
    expect(level.shoot(), isNotNull);
    expect(zombie.mood, Mood.flinching);
    measure(0.4);
    expect(heights.keys, containsAll([Mood.watching, Mood.roaming, Mood.screaming, Mood.hunting, Mood.flinching]));
    debugPrint('her head, middle heights: ${[for (final mood in heights.keys) '$mood ${middle(mood)}']}');
    for (final mood in [Mood.watching, Mood.roaming, Mood.screaming, Mood.flinching]) {
      expect(middle(mood), lessThan(middle(Mood.hunting) + 0.1), reason: '$mood');
    }
  });

  testWidgets('a hunting zombie comes straight at the player, without stepping side to side', (tester) async {
    final zombie = level.enemies.firstWhere((enemy) => enemy.kind == Kind.zombie);
    level.player.place(zombie.body.position.clone()..z += 12, 0);
    hold(1.5, []);
    expect(zombie.mood, Mood.hunting);
    final start = zombie.body.position.clone();
    var aside = 0.0;

    for (var k = 0; k < 24; k++) {
      hold(0.25, []);
      aside = math.max(aside, (zombie.body.position.x - start.x).abs());
    }

    debugPrint('the zombie strays ${aside.toStringAsFixed(2)} m aside');
    expect(aside, lessThan(0.15));
    expect(zombie.body.position.z - start.z, greaterThan(3));
  });

  testWidgets('one that neither sees nor hears the player roams where it started', (tester) async {
    // Far out past the asphalt, beyond any creature's sight.
    level.player.place(Vector3(0, 0, 140), 0);
    final starts = [for (final enemy in level.enemies) enemy.body.position.clone()];
    hold(8, []);

    for (final (k, enemy) in level.enemies.indexed) {
      expect(enemy.mood, isIn([Mood.watching, Mood.roaming]));
      expect(enemy.body.position.distanceTo(starts[k]), lessThan(Enemy.range * 1.5 + 1));
    }

    expect(
      level.enemies.where((enemy) => enemy.body.position.distanceTo(starts[level.enemies.indexOf(enemy)]) > 1),
      isNotEmpty,
    );
  });

  testWidgets('a shot is heard within 45 metres', (tester) async {
    level.player.place(Vector3(0, 0, 38), 0);
    level.player.look(0, -1000);
    expect(level.shoot(), isNull);

    for (final enemy in level.enemies) {
      final heard = enemy.body.position.distanceTo(level.player.position) < 45;
      expect(enemy.mood == Mood.screaming, heard);
    }
  });

  testWidgets('the player starts with 36 rounds: 6 in the revolver and 30 spare', (tester) async {
    expect(level.weapon.loaded, 6);
    expect(level.weapon.spare, 30);
    level.weapon
      ..loaded = 0
      ..spare = 0;
    level.restart();
    expect(level.weapon.loaded + level.weapon.spare, 36, reason: 'after Play again');
  });

  testWidgets('the revolver empties, clicks, and reloads from its spare rounds', (tester) async {
    level.player.place(Vector3(0, 0, 140), 0);
    level.player.look(0, -1000);
    final weapon = level.weapon;

    for (var k = 0; k < Weapon.capacity; k++) {
      expect(weapon.shoot(), isTrue);
      hold(0.6, []);
    }

    expect(weapon.loaded, 0);
    expect(weapon.shoot(), isFalse);
    expect(weapon.action, Handling.reloading);
    hold(Weapon.reloading + 0.1, []);
    expect(weapon.action, Handling.ready);
    expect(weapon.loaded, Weapon.capacity);
    expect(weapon.spare, Weapon.spareRounds - Weapon.capacity);
  });

  testWidgets('a reload swings the cylinder out, takes six fresh rounds in, and closes it', (tester) async {
    level.player.place(Vector3(0, 0, 140), 0);
    final weapon = level.weapon;
    hold(0.3, []);
    weapon.shoot();
    hold(0.7, []);
    // The cylinder in the revolver's own frame, in its centimetres: closed is where it sits in the frame, wherever the
    // gun is.
    Vector3 cylinder() =>
        weapon.base.worldToLocal(weapon.model.getObjectByName('cylinder')!.getWorldPosition(Vector3()));
    final closed = cylinder();
    final rounds = [for (var k = 1; k <= 6; k++) part('bullet$k')];
    weapon.reload();
    var open = 0.0;
    final moved = List.filled(6, 0.0);

    for (var k = 0; k < (Weapon.reloading * 60).round(); k++) {
      step();
      open = math.max(open, cylinder().distanceTo(closed));

      for (var j = 0; j < 6; j++) {
        moved[j] = math.max(moved[j], part('bullet${j + 1}').distanceTo(rounds[j]));
      }
    }

    step();
    debugPrint(
      'the cylinder swings out ${open.toStringAsFixed(1)} cm; the rounds move ${moved.map((m) => m.toStringAsFixed(2))}',
    );
    expect(open, greaterThan(2));

    // Every round leaves its chamber (thrown out, a fresh one put in); the cylinder ends back where it was.
    for (final distance in moved) {
      expect(distance, greaterThan(0.03));
    }

    expect(cylinder().distanceTo(closed), lessThan(0.1));
    expect(weapon.action, Handling.ready);
  });

  testWidgets('a reload throws six casings to the ground, and leaves each chamber empty until its fresh round', (
    tester,
  ) async {
    level.player.place(Vector3(0, 0, 140), 0);
    final weapon = level.weapon;
    hold(0.3, []);
    weapon.shoot();
    hold(0.7, []);
    weapon.reload();
    final empty = List.filled(6, false);
    var thrown = 0;
    var landed = 0;

    for (var k = 0; k < (Weapon.reloading * 60).round(); k++) {
      step();
      thrown = math.max(thrown, weapon.casings.length);
      landed = math.max(landed, weapon.casings.where((casing) => casing.lying).length);

      // Before the first fresh round goes in, all six chambers are empty at once.
      final frame = 15 + weapon.cycle.time * Weapon.frames;
      if (frame > Weapon.thrown + 1 && frame < Weapon.refilled) {
        for (final (j, round) in weapon.rounds.indexed) {
          empty[j] = !round.visible;
        }
      }
    }

    step();
    debugPrint('casings: $thrown thrown, $landed on the ground');
    expect(thrown, 6);

    // A casing is the round without its bullet: what it draws ends before the round's tip.
    double tip(BufferGeometry geometry) {
      final position = geometry.attributes['position'] as BufferAttribute;
      final index = geometry.index!;
      return [for (var i = 0; i < index.count; i++) position.getY(index.getX(i).toInt()).toDouble()].reduce(math.max);
    }

    expect(tip(weapon.shell.geometry), lessThan(Weapon.mouth));
    expect(tip((weapon.rounds.first as Mesh).geometry), greaterThan(Weapon.mouth + 1));
    expect(landed, 6);
    expect(empty, everyElement(isTrue));
    expect(weapon.rounds.every((round) => round.visible), isTrue);

    // They lie there a while, then go.
    hold(Weapon.kept, []);
    expect(weapon.casings, isEmpty);
  });

  testWidgets('paused, a hunting wrapper stops where it is, and goes on once playing again', (tester) async {
    final wrapper = level.enemies.firstWhere((enemy) => enemy.kind == Kind.wrapper);
    level.player.place(Vector3(-18, 0, 14), 0);
    hold(2, []);
    expect(wrapper.mood, isIn([Mood.hunting, Mood.lunging]));
    level.playing = false;
    final paused = wrapper.body.position.clone();
    hold(1, []);
    expect(wrapper.body.position.distanceTo(paused), 0);
    level.playing = true;
    hold(0.5, []);
    expect(wrapper.body.position.distanceTo(paused), greaterThan(0.5));
  });

  testWidgets('~ turns the help on, paused or playing, and off again', (tester) async {
    expect(level.help.value, isFalse);
    level.game.input.press('Backquote');
    step();
    level.game.input.release('Backquote');
    expect(level.help.value, isTrue);
    level.playing = false;
    level.game.input.press('Backquote');
    step();
    level.game.input.release('Backquote');
    level.playing = true;
    expect(level.help.value, isFalse);
  });

  testWidgets('Command-Q quits', (tester) async {
    var quit = false;
    level.onQuit = () => quit = true;
    level.game.input
      ..press('MetaLeft')
      ..press('KeyQ');
    step();
    level.game.input
      ..release('KeyQ')
      ..release('MetaLeft');
    level.onQuit = null;
    expect(quit, isTrue);
  });

  testWidgets('a shot pulls the trigger, the trigger finger with it, and turns the cylinder', (tester) async {
    level.player.place(Vector3(0, 0, 140), 0);
    final weapon = level.weapon;
    hold(0.3, []);
    final trigger = weapon.model.getObjectByName('trigger')!.quaternion.clone();
    final finger = weapon.model.getObjectByName('R_point2')!.quaternion.clone();
    final cylinder = weapon.model.getObjectByName('cylinder')!.quaternion.clone();
    var pulled = 0.0;
    var curled = 0.0;
    var turned = 0.0;
    weapon.shoot();

    for (var k = 0; k < 30; k++) {
      step();
      pulled = math.max(pulled, weapon.model.getObjectByName('trigger')!.quaternion.angleTo(trigger));
      curled = math.max(curled, weapon.model.getObjectByName('R_point2')!.quaternion.angleTo(finger));
      turned = math.max(turned, weapon.model.getObjectByName('cylinder')!.quaternion.angleTo(cylinder));
    }

    debugPrint('the trigger turns $pulled, the finger $curled, the cylinder $turned');
    expect(pulled, greaterThan(0.1));
    expect(curled, greaterThan(0.05));
    expect(turned, greaterThan(0.5));
  });

  testWidgets('a reload ends as the cylinder stops spinning, without the arms swinging again after it', (tester) async {
    final weapon = level.weapon;
    final cylinder = weapon.model.getObjectByName('cylinder')!;
    weapon.loaded = 0;
    weapon.reload();
    final ends = (Weapon.reloading * 60).round();
    var turned = cylinder.quaternion.clone();
    var last = 0;

    for (var k = 0; k < ends; k++) {
      step();
      if (cylinder.quaternion.angleTo(turned) > 1e-4) {
        last = k;
      }

      turned = cylinder.quaternion.clone();
    }

    debugPrint('the cylinder stops ${((ends - last) / 60).toStringAsFixed(2)} s before the reload ends');
    expect((ends - last) / 60, lessThan(0.2));
    step();
    expect(weapon.action, Handling.ready);
  });

  testWidgets('a reload does nothing with a full revolver', (tester) async {
    level.weapon.reload();
    expect(level.weapon.action, Handling.ready);
  });

  testWidgets('starting again during a reload leaves the revolver closed, ready and full', (tester) async {
    level.player.place(Vector3(0, 0, 140), 0);
    hold(0.3, []);
    level.weapon.shoot();
    hold(0.6, []);
    level.weapon.reload();
    hold(1.5, []);
    level.restart();
    hold(0.1, []);
    expect(level.weapon.action, Handling.ready);
    expect(level.weapon.loaded, Weapon.capacity);
    expect(level.weapon.cycle.isRunning(), isFalse);
  });

  testWidgets('a felled wrapper comes back where it started, but not while the player is near there', (tester) async {
    final wrapper = level.enemies.firstWhere((enemy) => enemy.kind == Kind.wrapper);
    final start = wrapper.body.position.clone();

    // Felled with the player close by: it stays gone however long they wait there.
    level.player.place(start.clone()..x += 5, 0);
    face(wrapper);
    level.shoot();
    hold(Enemy.comeback + 5, []);
    expect(wrapper.mood, Mood.gone);

    // Once they are away, it is back, whole, where it started.
    level.player.place(start.clone()..x += Enemy.away + 10, 0);
    hold(0.5, []);
    expect(wrapper.alive, isTrue);
    expect(wrapper.holder.visible, isTrue);
    expect(wrapper.body.position.distanceTo(start), lessThan(1));
  });

  testWidgets('a round aimed at a wrapper fells it near and far, out to 90 metres', (tester) async {
    for (final distance in [5.0, 15.0, 30.0, 60.0, 90.0]) {
      level.restart();
      final wrapper = level.enemies.firstWhere((enemy) => enemy.kind == Kind.wrapper);

      // Out past the south wall, on open asphalt with nothing in between.
      wrapper.body.position.set(-50, 0, 55);
      level.player.place(Vector3(-50 + distance, 0, 55), 0);
      step();
      face(wrapper);
      expect(level.shoot(), isNotNull, reason: 'at $distance m');
      expect(wrapper.mood, Mood.falling, reason: 'at $distance m');
    }
  });

  testWidgets('one revolver round takes a wrapper down, and it sinks away', (tester) async {
    final wrapper = level.enemies.firstWhere((enemy) => enemy.kind == Kind.wrapper);
    level.player.place(Vector3(-26, 0, 14), 0);
    hold(0.3, []);
    face(wrapper);
    level.shoot();
    expect(wrapper.health, 0);
    expect(wrapper.mood, Mood.falling);
    expect(level.weapon.loaded, Weapon.capacity - 1);
    hold(5, []);
    expect(wrapper.mood, Mood.gone);
  });

  testWidgets('its lunge bites, and enough bites kill', (tester) async {
    level.player.place(Vector3(-18, 0, 14), 0);
    hold(12, []);
    debugPrint('health after 12 s ${level.health.value}');
    expect(level.health.value, lessThan(100));
    hold(30, []);
    expect(level.health.value, 0);

    // The dead stand still.
    final at = level.player.position.clone();
    hold(1, ['KeyW']);
    expect(level.player.position.distanceTo(at), lessThan(0.01));
    level.restart();
    expect(level.health.value, 100);
  });

  testWidgets('a round in the head takes three of a creature\'s health, one in the chest two, one elsewhere one', (
    tester,
  ) async {
    for (final kind in [Kind.wrapper, Kind.doll, Kind.scissorman, Kind.zombie]) {
      for (final worth in [3, 2, 1]) {
        final left = kind.health - worth;
        level.restart();
        final enemy = level.enemies.firstWhere((each) => each.kind == kind);

        // From the zombie's side: from the front her hunched head stands before her chest.
        if (kind == Kind.zombie) {
          level.player.place(enemy.body.position.clone()..x += 6, 0);
        } else {
          level.player.place(enemy.body.position.clone()..z += 6, 0);
        }

        hold(0.05, []);
        aim(enemy.centre(kind.parts.firstWhere((part) => part.damage == worth)));
        expect(level.shoot(), isNotNull);
        expect(enemy.health, left, reason: '${kind.parts.first.from}: a round worth $worth');
        expect(enemy.mood, left == 0 ? Mood.falling : Mood.flinching);
      }
    }
  });

  testWidgets('a shot that misses leaves it whole', (tester) async {
    final wrapper = level.enemies.firstWhere((enemy) => enemy.kind == Kind.wrapper);
    level.player.place(Vector3(-26, 0, 14), 0);
    face(wrapper);
    level.player.look(-120, 0);
    level.shoot();
    expect(wrapper.health, 3);
  });

  testWidgets('views', (tester) async {
    await tester.runAsync(() async {
      Future<void> shot(String name, Vector3 at, double yaw, double pitch) async {
        level.player.place(at, yaw);
        level.player.look(0, -pitch / 0.0025);

        // A few frames, so the last shot's fire is out.
        for (var k = 0; k < 12; k++) {
          step();
        }

        level.renderer.render(level.scene, level.camera);
        await save(level.renderer, name);
      }

      await shot('yard_spawn', Vector3(0, 0, 30), 0, 0);
      await shot('yard_east', Vector3(0, 0, 0), -math.pi / 2, 0);
      await shot('yard_north', Vector3(-10, 0, 10), 0.3, 0.05);
      await shot('yard_west', Vector3(10, 0, -10), math.pi / 2 + 0.3, 0);
      await shot('yard_south', Vector3(0, 0, -20), math.pi, 0);
      await shot('yard_pipes', Vector3(0, 0, -4), -0.54, 0.1);
      await shot('wall_south', Vector3(-14, 0, 33), math.pi, 0.05);
      await shot('wall_corner', Vector3(-25, 0, 35), 2.3, 0.05);
      await shot('wall_east', Vector3(26, 0, -16.4), -math.pi / 2, 0.05);
      await shot('wall_north', Vector3(24, 0, -30), 0.2, 0.1);
      await shot('wall_southeast', Vector3(30, 0, 37), -math.pi / 2 - 0.2, 0.05);
      await shot('wall_behind_east', Vector3(48, 0, -36), math.pi, 0.05);
      await shot('wall_behind_north', Vector3(-4, 0, -70), -math.pi / 2, 0.05);

      // The arch face on, from the side its support towers stand on.
      final arch = Box3().setFromObject(level.yard.getObjectByName('Pipes_arch')!).getCenter(Vector3());
      await shot('yard_arch', Vector3(arch.x + 9, 0, arch.z), math.pi / 2, 0.15);

      // A shot at the barn, just after it leaves (the fire at the muzzle), then a moment later (the shell in the air).
      level.player.place(Vector3(-14, 0, 8), math.pi / 2);
      hold(0.5, []);
      final hit = level.shoot();
      debugPrint('barn hit ${hit?.toArray()}');
      step();
      level.renderer.render(level.scene, level.camera);
      await save(level.renderer, 'shot_flash');
      hold(0.12, []);
      level.renderer.render(level.scene, level.camera);
      await save(level.renderer, 'shot_after');
      hold(1, []);
      level.renderer.render(level.scene, level.camera);
      await save(level.renderer, 'shot_mark');

      // The mark close up.
      final close = PerspectiveCamera(40, 1.6, 0.01, 50)
        ..position.copy(hit!).add(Vector3(1.2, 0.2, 0.3))
        ..lookAt(hit);
      level.renderer.render(level.scene, close);
      await save(level.renderer, 'shot_close');

      // A wrapper coming, near, and falling.
      level.restart();
      final wrapper = level.enemies.firstWhere((enemy) => enemy.kind == Kind.wrapper);
      level.player.place(Vector3(-12, 0, 13), 0);
      hold(3, []);
      face(wrapper);
      level.renderer.render(level.scene, level.camera);
      await save(level.renderer, 'wrapper_coming');
      hold(1.6, []);
      face(wrapper);
      level.player.look(0, 40);
      level.renderer.render(level.scene, level.camera);
      await save(level.renderer, 'wrapper_near');

      face(wrapper);
      level.shoot();
      hold(0.8, []);
      level.renderer.render(level.scene, level.camera);
      await save(level.renderer, 'wrapper_down');
      final low = PerspectiveCamera(50, 1.6, 0.05, 100)
        ..position.copy(wrapper.body.position).add(Vector3(2.5, 1.2, 1.5))
        ..lookAt(wrapper.body.position);
      level.renderer.render(level.scene, low);
      await save(level.renderer, 'wrapper_lying');

      // The revolver: held, just fired, and at four moments of its reload.
      level.restart();
      level.player.place(Vector3(0, 0, 0), -math.pi / 2);
      hold(0.3, []);
      level.renderer.render(level.scene, level.camera);
      await save(level.renderer, 'revolver_held');
      level.shoot();
      step();
      level.renderer.render(level.scene, level.camera);
      await save(level.renderer, 'revolver_fired');
      hold(0.6, []);
      level.weapon.reload();

      for (final (name, at) in [('open', 0.6), ('ejected', 1.1), ('loading', 1.75), ('closing', 2.6)]) {
        hold(at - level.weapon.reloadTime, []);
        level.renderer.render(level.scene, level.camera);
        await save(level.renderer, 'revolver_$name');
      }

      // A reload: the casings just thrown out, the empty cylinder, and the casings on the ground.
      level.restart();
      level.player.place(Vector3(0, 0, 0), -math.pi / 2);
      hold(0.3, []);
      level.weapon.shoot();
      hold(0.7, []);
      level.weapon.reload();

      Future<void> until(double frame, String name) async {
        while (15 + level.weapon.cycle.time * Weapon.frames < frame) {
          step();
        }

        level.renderer.render(level.scene, level.camera);
        await save(level.renderer, name);
      }

      await until(Weapon.thrown + 2, 'reload_thrown');
      await until(Weapon.thrown + 6, 'reload_falling');
      await until(Weapon.refilled - 1, 'reload_empty');
      hold(1.5, []);
      final lying = Vector3();

      for (final casing in level.weapon.casings) {
        lying.addScaledVector(casing.mesh.position, 1 / level.weapon.casings.length);
      }

      final down = PerspectiveCamera(40, 1.6, 0.01, 50)
        ..position.copy(lying).add(Vector3(0.5, 0.12, 0.5))
        ..lookAt(lying);
      level.renderer.render(level.scene, down);
      await save(level.renderer, 'reload_ground');

      // A doll coming.
      level.restart();
      final doll = level.enemies.firstWhere((enemy) => enemy.kind == Kind.doll);
      level.player.place(doll.body.position.clone()..x += 14, 0);
      hold(2.2, []);
      face(doll);
      level.renderer.render(level.scene, level.camera);
      await save(level.renderer, 'doll_coming');

      // A scissorman rearing up at the player, then dying.
      level.restart();
      final scissorman = level.enemies.firstWhere((enemy) => enemy.kind == Kind.scissorman);
      level.player.place(scissorman.body.position.clone()..x += 7, 0);
      hold(0.8, []);
      face(scissorman);
      level.renderer.render(level.scene, level.camera);
      await save(level.renderer, 'scissorman_rearing');
      hold(2.4, []);
      face(scissorman);
      level.renderer.render(level.scene, level.camera);
      await save(level.renderer, 'scissorman_coming');
      face(scissorman);
      level.shoot();
      hold(1.6, []);
      level.renderer.render(level.scene, level.camera);
      await save(level.renderer, 'scissorman_dying');

      // A zombie, standing, then flying at the player.
      level.restart();
      final zombie = level.enemies.firstWhere((enemy) => enemy.kind == Kind.zombie);
      level.player.place(zombie.body.position.clone()..z += 7, 0);
      face(zombie);
      level.renderer.render(level.scene, level.camera);
      await save(level.renderer, 'zombie_standing');
      hold(1.6, []);
      face(zombie);
      level.renderer.render(level.scene, level.camera);
      await save(level.renderer, 'zombie_coming');

      // The revolver from the side, in the hand.
      level.restart();
      level.player.place(Vector3(0, 0, 0), -math.pi / 2);
      hold(0.3, []);
      level.camera.updateMatrixWorld(true);
      final grip = level.weapon.base.getWorldPosition(Vector3());
      final side = PerspectiveCamera(35, 1.6, 0.01, 50)
        ..position.copy(grip).add(Vector3(0, 0.05, 0.6))
        ..lookAt(grip);
      level.renderer.render(level.scene, side);
      await save(level.renderer, 'revolver_side');

      final fog = level.scene.fog;
      level.scene.fog = null;
      level.camera
        ..position.set(0, 120, 70)
        ..lookAt(Vector3(0, 0, 0));
      level.renderer.render(level.scene, level.camera);
      await save(level.renderer, 'yard_top');
      level.scene.fog = fog;
      debugPrint(const JsonEncoder.withIndent('\t').convert(level.renderer.recorded!.toList()..sort()));
    });
  });
}
