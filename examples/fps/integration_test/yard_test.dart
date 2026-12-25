import 'dart:convert';
import 'dart:math' as math;

import 'package:ent_flutter/ent_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fps/enemy.dart';
import 'package:fps/main.dart';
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

  // Turns the player to face [enemy]'s chest.
  void face(Enemy enemy) {
    final to = enemy.body.position.clone()..y += 1.1;
    final from = level.player.eye;
    level.player
      ..yaw = math.atan2(-(to.x - from.x), -(to.z - from.z))
      ..pitch = math.atan2(to.y - from.y, Vector2(to.x - from.x, to.z - from.z).length());
    level.player.look(0, 0);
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

  testWidgets('the fence stops it', (tester) async {
    level.player.place(Vector3(-10, 0, 30), math.pi);
    hold(4, ['KeyW']);
    debugPrint('at fence ${level.player.position.toArray()}');
    expect(level.player.position.z, inInclusiveRange(37, 39.9));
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

  testWidgets('a creature that sees the player screams, then comes', (tester) async {
    final enemy = level.enemies.first;
    level.player.place(Vector3(-18, 0, 14), 0);
    hold(0.5, []);
    expect(enemy.mood, Mood.screaming);
    final start = enemy.body.position.distanceTo(level.player.position);
    hold(3, []);
    expect(enemy.mood, isIn([Mood.hunting, Mood.lunging]));
    expect(enemy.body.position.distanceTo(level.player.position), lessThan(start - 1));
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

  testWidgets('a reload tilts the revolver about the grip, and the left hand loads it', (tester) async {
    level.player.place(Vector3(0, 0, 140), 0);
    final weapon = level.weapon;
    hold(0.3, []);
    weapon.shoot();
    hold(0.7, []);

    // Out of a reload the left arm is folded away.
    expect(weapon.shoulder.scale.x, lessThan(0.01));
    weapon.reload();
    final rest = Weapon.rest.clone();
    var farthest = 0.0;
    var nearest = double.infinity;

    for (var k = 0; k < (Weapon.reloading * 60).round(); k++) {
      step();
      final grip = rest.clone().applyMatrix4(
        Matrix4()..compose(weapon.kick.position, weapon.kick.quaternion, weapon.kick.scale),
      );
      farthest = math.max(farthest, grip.distanceTo(rest));

      // While the loader is up, the left hand holds it, within a hand's breadth of the rounds it carries.
      if (weapon.loader.visible) {
        final carried = Box3().setFromObject(weapon.loader).getCenter(Vector3());
        nearest = math.min(nearest, weapon.left.getWorldPosition(Vector3()).distanceTo(carried));
        expect(weapon.shoulder.scale.x, 1);
      }
    }

    debugPrint('grip moves at most $farthest; the left hand comes within $nearest of the loader');
    expect(farthest, lessThan(0.08));
    expect(nearest, lessThan(0.12));
    expect(weapon.loader.visible, isFalse);
    expect(weapon.rounds.visible, isTrue);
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
    expect(level.weapon.loader.visible, isFalse);
    expect(level.weapon.rounds.visible, isTrue);
    expect(level.weapon.shoulder.scale.x, lessThan(0.01));
  });

  testWidgets('one revolver round takes a creature down, and it sinks away', (tester) async {
    final enemy = level.enemies.first;
    level.player.place(Vector3(-26, 0, 14), 0);
    hold(0.3, []);
    face(enemy);
    level.shoot();
    expect(enemy.health, 0);
    expect(enemy.mood, Mood.falling);
    expect(level.weapon.loaded, Weapon.capacity - 1);
    hold(5, []);
    expect(enemy.mood, Mood.gone);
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

  testWidgets('a shot that misses leaves it whole', (tester) async {
    final enemy = level.enemies.first;
    level.player.place(Vector3(-26, 0, 14), 0);
    face(enemy);
    level.player.look(-120, 0);
    level.shoot();
    expect(enemy.health, 3);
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

      // A creature coming, near, and falling.
      level.restart();
      final enemy = level.enemies.first;
      level.player.place(Vector3(-12, 0, 13), 0);
      hold(3, []);
      face(enemy);
      level.renderer.render(level.scene, level.camera);
      await save(level.renderer, 'enemy_coming');
      hold(1.6, []);
      face(enemy);
      level.player.look(0, 40);
      level.renderer.render(level.scene, level.camera);
      await save(level.renderer, 'enemy_near');

      face(enemy);
      level.shoot();
      hold(0.8, []);
      level.renderer.render(level.scene, level.camera);
      await save(level.renderer, 'enemy_down');
      final low = PerspectiveCamera(50, 1.6, 0.05, 100)
        ..position.copy(enemy.body.position).add(Vector3(2.5, 1.2, 1.5))
        ..lookAt(enemy.body.position);
      level.renderer.render(level.scene, low);
      await save(level.renderer, 'enemy_lying');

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

      // The revolver from the side, in the hand.
      level.restart();
      level.player.place(Vector3(0, 0, 0), -math.pi / 2);
      hold(0.3, []);
      level.camera.updateMatrixWorld(true);
      final grip = level.weapon.frame.getWorldPosition(Vector3());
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
