import 'dart:io';
import 'dart:ui' as ui;

import 'package:ent_flutter/ent_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:voxels/main.dart';

// The character in the app: W walks it away from the camera, which follows it. Frames are written as PNGs to the
// app's temporary directory (character_before.png, character_after.png) for looking at.

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('W walks the character away from the camera, and the camera follows', (tester) async {
    await tester.runAsync(() async {
      final landscape = Landscape(await FlutterGpuRenderer.create(antialias: true));
      final input = landscape.game.input;
      landscape.renderer.setSize(800, 500);
      landscape.camera
        ..aspect = 800 / 500
        ..updateProjectionMatrix();

      var time = Duration.zero;

      Future<void> frames(int count, [String? name]) async {
        for (var k = 0; k < count; k++) {
          time += const Duration(microseconds: 16667);
          landscape.game.frame(time);
        }

        landscape.renderer.render(landscape.scene, landscape.camera);
        final image = landscape.renderer.texture!.asImage();

        if (name != null) {
          final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
          File('${Directory.systemTemp.path}/$name.png').writeAsBytesSync(png.buffer.asUint8List());
        }
      }

      await frames(2, 'character_before');

      final start = landscape.character.position.clone();
      final offset = landscape.camera.position.clone().sub(landscape.controls.target);

      input.press('KeyW');
      await frames(60);
      input.release('KeyW');
      await frames(30, 'character_after');

      final moved = landscape.character.position.clone().sub(start);

      // The camera starts behind the character along +z, so walking away from it goes toward -z.
      expect(moved.z, lessThan(-4));
      expect(moved.x.abs(), lessThan(0.5));
      expect(landscape.character.grounded, isTrue);
      expect(landscape.camera.position.clone().sub(landscape.controls.target).distanceTo(offset), lessThan(0.5));
    });
  });
}
