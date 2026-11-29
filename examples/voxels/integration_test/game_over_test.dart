import 'package:ent_flutter/ent_flutter.dart';
import 'package:flutter/widgets.dart' hide Color, Texture;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:voxels/game_over.dart';
import 'package:voxels/main.dart';

// The whole app: once the character's health is gone the Game Over screen shows, and Play again or Enter starts a
// fresh game, without the click that asked for it firing a rocket.

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late Landscape landscape;

  // Lets the app run its own frames for a while.
  Future<void> settle(WidgetTester tester) async {
    for (var k = 0; k < 10; k++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  Future<void> start(WidgetTester tester) async {
    landscape = (await tester.runAsync(() async => Landscape(await FlutterGpuRenderer.create(antialias: true))))!;
    await tester.binding.setSurfaceSize(const Size(1000, 600));
    await tester.pumpWidget(App(landscape));
    await settle(tester);
    expect(find.byType(GameOver), findsNothing);

    landscape.character.hurt(1000);
    await settle(tester);
    expect(find.byType(GameOver), findsOneWidget);
  }

  testWidgets('Play again starts a fresh game, and its click fires nothing', (tester) async {
    await start(tester);

    await tester.tap(find.text('Play again'));
    await settle(tester);

    expect(find.byType(GameOver), findsNothing);
    expect(landscape.character.health.value, 100);
    expect(landscape.rockets, isEmpty);
  });

  testWidgets('Enter starts a fresh game too', (tester) async {
    await start(tester);

    landscape.game.input.press('Enter');
    await settle(tester);
    landscape.game.input.release('Enter');
    await settle(tester);

    expect(find.byType(GameOver), findsNothing);
    expect(landscape.character.health.value, 100);
  });
}
