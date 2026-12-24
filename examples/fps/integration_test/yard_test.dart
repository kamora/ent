import 'dart:convert';
import 'dart:math' as math;

import 'package:ent_flutter/ent_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fps/main.dart';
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

  // Runs the game for [seconds] at 60 frames a second with [keys] held.
  void hold(double seconds, List<String> keys) {
    for (final key in keys) {
      level.game.input.press(key);
    }

    for (var k = 0; k < (seconds * 60).round(); k++) {
      level.frame(1 / 60);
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
      level.frame(1 / 60);
      top = math.max(top, level.player.position.y);
    }

    level.game.input.release('Space');
    hold(0.5, []);
    debugPrint('jump top $top');
    expect(top, inInclusiveRange(0.6, 1));
    expect(level.player.position.y, closeTo(0, 0.05));
  });

  testWidgets('views', (tester) async {
    await tester.runAsync(() async {
      Future<void> shot(String name, Vector3 at, double yaw, double pitch) async {
        level.player.place(at, yaw);
        level.player.look(0, -pitch / 0.0025);
        level.renderer.render(level.scene, level.camera);
        await save(level.renderer, name);
      }

      await shot('yard_spawn', Vector3(0, 0, 30), 0, 0);
      await shot('yard_east', Vector3(0, 0, 0), -math.pi / 2, 0);
      await shot('yard_north', Vector3(-10, 0, 10), 0.3, 0.05);
      await shot('yard_west', Vector3(10, 0, -10), math.pi / 2 + 0.3, 0);
      await shot('yard_south', Vector3(0, 0, -20), math.pi, 0);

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
