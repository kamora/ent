// Copied into the quickstart's app by check.sh: runs the app and checks the frame it shows, which it saves as
// quickstart.png in the app's temporary directory (on macOS, in its container).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:ent_flutter/ent_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hello_ent/main.dart' as app;
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the quickstart app draws its cube', (tester) async {
    await tester.runAsync(app.main);
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 16)));
    }

    final renderer = tester.widget<EntView>(find.byType(EntView)).renderer as FlutterGpuRenderer;
    final image = renderer.texture!.asImage();
    final png = (await tester.runAsync(() => image.toByteData(format: ui.ImageByteFormat.png)))!;
    File('${Directory.systemTemp.path}/quickstart.png').writeAsBytesSync(png.buffer.asUint8List());

    // The middle of the frame is the cube, green and lit; the corner is the background, 0x202020.
    final raw = (await tester.runAsync(image.toByteData))!;
    List<int> pixel(int x, int y) => [for (var i = 0; i < 3; i++) raw.getUint8((y * image.width + x) * 4 + i)];
    expect(pixel(2, 2), [0x20, 0x20, 0x20]);
    final middle = pixel(image.width ~/ 2, image.height ~/ 2);
    expect(middle[1], greaterThan(middle[0] + 30), reason: 'the cube is green: $middle');
  });
}
