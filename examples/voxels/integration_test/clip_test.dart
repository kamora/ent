import 'dart:io';

import 'package:ent_flutter/ent_flutter.dart' show Vector2;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:voxels/main.dart';

import 'frames.dart';

// Records a clip of the app for the website: from the beach, the character fires two rockets at the grass among the
// creatures, which run from the blasts. The game steps at 60 fps and every second frame is written to clip/ in the app's
// temporary directory as 000.png, 001.png, ..., 30 frames a second, for `ffmpeg` to turn into a GIF or a video. The size
// is 640 by 400 unless `--dart-define=WIDTH=1920 --dart-define=HEIGHT=1080` asks for another, such as the site's hero.

const width = int.fromEnvironment('WIDTH', defaultValue: 640);
const height = int.fromEnvironment('HEIGHT', defaultValue: 400);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a clip of the voxels demo', (tester) async {
    await tester.runAsync(() async {
      final landscape = Landscape(await createRenderer());
      landscape.renderer.setSize(width.toDouble(), height.toDouble());
      landscape.camera
        ..aspect = width / height
        ..updateProjectionMatrix();

      final directory = Directory('${Directory.systemTemp.path}/clip');
      if (directory.existsSync()) {
        directory.deleteSync(recursive: true);
      }

      directory.createSync();

      var time = Duration.zero;
      var count = 0;

      Future<void> seconds(double length) async {
        for (var k = 0; k < (length * 30).round(); k++) {
          for (var step = 0; step < 2; step++) {
            time += const Duration(microseconds: 16667);
            landscape.game.frame(time);
          }

          landscape.renderer.render(landscape.scene, landscape.camera);
          await save(landscape.renderer, 'clip/${'$count'.padLeft(3, '0')}');
          count++;
        }
      }

      await seconds(1.5);
      expect(landscape.launch(Vector2(0.45, 0.2)), isNotNull);
      await seconds(3);
      expect(landscape.launch(Vector2(0.2, 0.3)), isNotNull);
      await seconds(3.5);
      expect(count, 240);
    });
  });
}
