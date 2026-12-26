import 'dart:convert';
import 'dart:math' as math;

import 'package:ent_flutter/ent_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fps/enemy.dart';
import 'package:fps/main.dart';
import 'package:fps/player.dart';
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

  testWidgets('nobody walks out of the yard: from anywhere along its edges, running and jumping outwards', (
    tester,
  ) async {
    final out = <String>[];
    final box = Box3().setFromObject(level.yard.getObjectByName('Building_3')!);
    bool inShed(Vector3 at) => at.x > box.min.x && at.x < box.max.x && at.z > box.min.z && at.z < box.max.z;

    // Lines every half metre along each side, short of the corners, from 4 metres inside it, straight out, with the
    // player facing out.
    for (final (side, from, to, yaw) in [
      ('east', -39.0, 39.0, -math.pi / 2),
      ('west', -39.0, 39.0, math.pi / 2),
      ('north', -31.0, 31.0, 0.0),
      ('south', -31.0, 31.0, math.pi),
    ]) {
      for (var along = from; along <= to; along += 0.5) {
        final start = switch (side) {
          'east' => Vector3(28, 0, along),
          'west' => Vector3(-28, 0, along),
          'north' => Vector3(along, 0, -36),
          _ => Vector3(along, 0, 36),
        };
        level.player.place(start, yaw);

        for (var k = 0; k < 240; k++) {
          level.player.step(1 / 60, 1, 0, jump: k % 40 == 0, running: true);
        }

        // The open-fronted shed on the east side lets one in, as far as its back wall.
        final at = level.player.position;
        if (inShed(at)) {
          continue;
        }

        if (at.x.abs() > 33.5 || at.z.abs() > 41.5) {
          out.add('$side ${along.toStringAsFixed(1)} to ${at.x.toStringAsFixed(0)},${at.z.toStringAsFixed(0)}');
        }
      }
    }

    // Nor out of the shed, through its sides or its back.
    for (final yaw in [0.0, math.pi, -math.pi / 2]) {
      level.player.place(box.getCenter(Vector3())..y = 0, yaw);

      for (var k = 0; k < 240; k++) {
        level.player.step(1 / 60, 1, 0, jump: k % 40 == 0, running: true);
      }

      if (!inShed(level.player.position)) {
        out.add('the shed, facing $yaw');
      }
    }

    debugPrint('walked out at: $out');
    expect(out, isEmpty);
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

  testWidgets('a doll grabs once within reach, and one revolver round fells it', (tester) async {
    final doll = level.enemies.firstWhere((enemy) => enemy.kind == Kind.doll);
    level.player.place(doll.body.position.clone()..x += 4, 0);
    final before = level.health.value;
    hold(3, []);
    expect(level.health.value, lessThan(before));
    face(doll);
    hold(0.6, []);
    face(doll);
    expect(level.shoot(), isNotNull);
    expect(doll.mood, Mood.falling);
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

  testWidgets('paused, a hunting creature stops where it is, and goes on once playing again', (tester) async {
    final enemy = level.enemies.first;
    level.player.place(Vector3(-18, 0, 14), 0);
    hold(2, []);
    expect(enemy.mood, isIn([Mood.hunting, Mood.lunging]));
    level.playing = false;
    final paused = enemy.body.position.clone();
    hold(1, []);
    expect(enemy.body.position.distanceTo(paused), 0);
    level.playing = true;
    hold(0.5, []);
    expect(enemy.body.position.distanceTo(paused), greaterThan(0.5));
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

  testWidgets('a felled creature comes back where it started, but not while the player is near there', (tester) async {
    final enemy = level.enemies.first;
    final start = enemy.body.position.clone();

    // Felled with the player close by: it stays gone however long they wait there.
    level.player.place(start.clone()..x += 5, 0);
    face(enemy);
    level.shoot();
    hold(Enemy.comeback + 5, []);
    expect(enemy.mood, Mood.gone);

    // Once they are away, it is back, whole, where it started.
    level.player.place(start.clone()..x += Enemy.away + 10, 0);
    hold(0.5, []);
    expect(enemy.alive, isTrue);
    expect(enemy.holder.visible, isTrue);
    expect(enemy.body.position.distanceTo(start), lessThan(1));
  });

  testWidgets('a round aimed at a creature fells it near and far, out to 90 metres', (tester) async {
    for (final distance in [5.0, 15.0, 30.0, 60.0, 90.0]) {
      level.restart();
      final enemy = level.enemies.first;

      // Out past the south fence, on open asphalt with nothing in between.
      enemy.body.position.set(-50, 0, 55);
      level.player.place(Vector3(-50 + distance, 0, 55), 0);
      face(enemy);
      expect(level.shoot(), isNotNull, reason: 'at $distance m');
      expect(enemy.mood, Mood.falling, reason: 'at $distance m');
    }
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
      await shot('yard_pipes', Vector3(0, 0, -4), -0.54, 0.1);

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
