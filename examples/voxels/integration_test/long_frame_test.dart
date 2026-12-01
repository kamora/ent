import 'package:ent_flutter/ent_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:voxels/character.dart';
import 'package:voxels/main.dart';

// A frame that comes long after the one before, as after the window was hidden: the game goes on from where it
// stopped, so the character standing in the water has not drowned meanwhile.

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a long pause between frames moves the game on by one short step', (tester) async {
    await tester.runAsync(() async {
      final landscape = Landscape(await FlutterGpuRenderer.create(antialias: true));
      final character = landscape.character;
      var time = Duration.zero;

      void frames(int count) {
        for (var k = 0; k < count; k++) {
          time += const Duration(microseconds: 16667);
          landscape.game.frame(time);
        }
      }

      // A crater under its feet, deep below the water's surface: it drops into the water.
      landscape.world
        ..removeSphere(character.position.clone(), 6)
        ..update();
      frames(60);
      expect(character.position.y, lessThan(Landscape.sea));
      expect(character.health.value, Character.fullHealth);

      final start = landscape.game.time;
      time += const Duration(seconds: 100);
      landscape.game.frame(time);

      expect(landscape.game.time - start, closeTo(landscape.game.longest, 1e-9));
      expect(character.dead, isFalse);
      expect(character.health.value, Character.fullHealth);
    });
  });
}
