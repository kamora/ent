import 'dart:io';
import 'dart:ui' as ui;

import 'package:ent_flutter/ent_flutter.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart' show FractionallySizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:fps/main.dart';
import 'package:fps/mouse.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // The whole window, HUD and all, written to hud.png in the app's temporary directory for a look.
  testWidgets('the HUD shows a health bar, the rounds in the gun as bullets, and the spare rounds', (tester) async {
    final level = await tester.runAsync(() async => Level.load(await FlutterGpuRenderer.create(antialias: true)));
    level!.player.place(Vector3(0, 0, 0), -1.5707963);
    level.health.value = 55;
    await tester.pumpWidget(App(level, Mouse()));

    for (var k = 0; k < 40; k++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 16));
    }

    expect(tester.widget<FractionallySizedBox>(find.byType(FractionallySizedBox)).widthFactor, 0.55);
    expect(find.text('55'), findsNothing);

    // The game starts paused, with no help until ~ asks for it.
    expect(find.text('Paused'), findsOneWidget);
    expect(find.textContaining('W A S D'), findsNothing);
    expect(level.sounds, isNotNull, reason: 'the game plays sound');
    expect(level.ambience, isNotNull, reason: 'the ambience waits for the game to play');
    expect(find.text('30'), findsOneWidget);
    expect(tester.widget<Rounds>(find.byType(Rounds)).loaded, 6);
    expect(tester.widget<Rounds>(find.byType(Rounds)).capacity, 6);

    // A shot takes one bullet off the row; the spare rounds stay.
    level.weapon.shoot();
    for (var k = 0; k < 4; k++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 16));
    }

    expect(tester.widget<Rounds>(find.byType(Rounds)).loaded, 5);
    expect(find.text('30'), findsOneWidget);

    final view = tester.binding.renderViews.first;
    final layer = view.debugLayer! as OffsetLayer;
    final image = await tester.runAsync(() => layer.toImage(Offset.zero & view.size, pixelRatio: 1));
    final png = await tester.runAsync(() => image!.toByteData(format: ui.ImageByteFormat.png));
    File('${Directory.systemTemp.path}/hud.png').writeAsBytesSync(png!.buffer.asUint8List());

    // A click does not play: only Escape does, and Escape pauses again.
    await tester.tapAt(const Offset(400, 300));
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.text('Paused'), findsOneWidget);
    Future<void> escape() async {
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      for (var k = 0; k < 4; k++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    await escape();
    expect(find.text('Paused'), findsNothing);
    expect(level.ambience, isNull, reason: 'the ambience started with the game');
    expect(level.clips, isNull, reason: 'the sounds now and again started with the game');
    await escape();
    expect(find.text('Paused'), findsOneWidget);
  });
}
