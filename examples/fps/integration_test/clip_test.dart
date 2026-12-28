import 'dart:io';
import 'dart:math' as math;

import 'package:ent_flutter/ent_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fps/enemy.dart';
import 'package:fps/main.dart';
import 'package:integration_test/integration_test.dart';

import 'frames.dart';

// Records a clip of the app for the website: in the yard a wrapper sees the player, screams and runs at them, and one
// round in the head fells it close; then the player turns to a doll walking in and fells her with two, throwing
// sparks. The game steps at 60 fps and every second frame is written to clip/ in the app's temporary directory as
// 000.png, 001.png, ..., 30 frames a second, for `ffmpeg` to turn into a GIF or a video. The size is 640 by 400 unless
// `--dart-define=WIDTH=1920 --dart-define=HEIGHT=1080` asks for another.

const width = int.fromEnvironment('WIDTH', defaultValue: 640);
const height = int.fromEnvironment('HEIGHT', defaultValue: 400);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a clip of the fps example', (tester) async {
    await tester.runAsync(() async {
      final renderer = await FlutterGpuRenderer.create(antialias: true);
      renderer.setSize(width.toDouble(), height.toDouble());
      final level = await Level.load(renderer);
      level.camera
        ..aspect = width / height
        ..updateProjectionMatrix();
      level.playing = true;

      final directory = Directory('${Directory.systemTemp.path}/clip');
      if (directory.existsSync()) {
        directory.deleteSync(recursive: true);
      }

      directory.createSync();
      var count = 0;

      // Where the player looks: at [enemy]'s head, the nearer one if it has two.
      (double, double) towards(Enemy enemy) {
        final eye = level.player.eye;
        final heads = [for (final part in enemy.kind.parts.where((part) => part.damage == 3)) enemy.centre(part)];
        final to = heads.reduce((near, head) => head.distanceTo(eye) < near.distanceTo(eye) ? head : near);
        return (
          math.atan2(-(to.x - eye.x), -(to.z - eye.z)),
          math.atan2(to.y - eye.y, Vector2(to.x - eye.x, to.z - eye.z).length()),
        );
      }

      // Runs the game for a fifteenth of a second, the view gliding onto [enemy]'s head, and records its last frame.
      Future<void> frame(Enemy enemy) async {
        for (var step = 0; step < 2; step++) {
          final (yaw, pitch) = towards(enemy);
          final turn = (yaw - level.player.yaw + math.pi) % (2 * math.pi) - math.pi;
          level.player
            ..yaw += turn * 0.12
            ..pitch += (pitch - level.player.pitch) * 0.12;
          level.player.look(0, 0);
          level.frame(1 / 60);
          level.game.input.endFrame();
        }

        level.renderer.render(level.scene, level.camera);
        await save(level.renderer, 'clip/${'$count'.padLeft(3, '0')}');
        count++;
      }

      // Records [length] seconds, looking at [enemy].
      Future<void> seconds(double length, Enemy enemy) async {
        for (var k = 0; k < (length * 30).round(); k++) {
          await frame(enemy);
        }
      }

      // Records until [enemy] is within [distance] metres.
      Future<void> near(Enemy enemy, double distance) async {
        while (enemy.body.position.distanceTo(level.player.position) > distance) {
          await frame(enemy);
        }
      }

      // Fires once the view has settled on [enemy]'s head.
      void fire(Enemy enemy) {
        final (yaw, pitch) = towards(enemy);
        level.player
          ..yaw = yaw
          ..pitch = pitch;
        level.player.look(0, 0);
        expect(level.shoot(), isNotNull);
      }

      final wrapper = level.enemies.firstWhere((enemy) => enemy.kind == Kind.wrapper);
      final doll = level.enemies.firstWhere((enemy) => enemy.kind == Kind.doll);
      level.player.place(Vector3(-19, 0, 14), 0);
      level.player
        ..yaw = towards(wrapper).$1
        ..pitch = towards(wrapper).$2;

      await near(wrapper, 3.5);
      fire(wrapper);
      expect(wrapper.alive, isFalse);
      await seconds(1.2, wrapper);
      await near(doll, 4);
      fire(doll);
      await seconds(0.6, doll);
      fire(doll);
      expect(doll.alive, isFalse);
      await seconds(1.5, doll);
      debugPrint('$count frames');
    });
  });
}
