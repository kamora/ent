import 'dart:io';
import 'dart:ui' as ui;

import 'package:ent_flutter/ent_flutter.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fps/main.dart';
import 'package:fps/mouse.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // The whole window, HUD and all, written to hud.png in the app's temporary directory for a look.
  testWidgets('the HUD shows health, the rounds in the gun as bullets, and the spare rounds', (tester) async {
    final level = await tester.runAsync(() async => Level.load(await FlutterGpuRenderer.create(antialias: true)));
    level!.player.place(Vector3(0, 0, 0), -1.5707963);
    level.health.value = 55;
    await tester.pumpWidget(App(level, Mouse()));

    for (var k = 0; k < 40; k++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 16));
    }

    expect(find.text('55'), findsOneWidget);
    expect(find.text('18'), findsOneWidget);
    expect(tester.widget<Rounds>(find.byType(Rounds)).loaded, 6);
    expect(tester.widget<Rounds>(find.byType(Rounds)).capacity, 6);

    // A shot takes one bullet off the row; the spare rounds stay.
    level.weapon.shoot();
    for (var k = 0; k < 4; k++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 16));
    }

    expect(tester.widget<Rounds>(find.byType(Rounds)).loaded, 5);
    expect(find.text('18'), findsOneWidget);

    final view = tester.binding.renderViews.first;
    final layer = view.debugLayer! as OffsetLayer;
    final image = await tester.runAsync(() => layer.toImage(Offset.zero & view.size, pixelRatio: 1));
    final png = await tester.runAsync(() => image!.toByteData(format: ui.ImageByteFormat.png));
    File('${Directory.systemTemp.path}/hud.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}
