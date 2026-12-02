import 'dart:math' as math;

import 'package:ent_flutter/ent_flutter.dart' show Joystick, TouchButton, Vector3;
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' hide Color, Texture;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:voxels/main.dart';

// The whole app with the phones' touch controls, which show on any device here, since the test takes the platform
// for iOS: the joystick walks the character, the Jump button makes it jump, and neither turns the camera or fires.

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late Landscape landscape;

  // Lets the app run its own frames for a while, calling [each] after every one.
  Future<void> settle(WidgetTester tester, [void Function()? each]) async {
    for (var k = 0; k < 10; k++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 16));
      each?.call();
    }
  }

  Future<void> start(WidgetTester tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    landscape = (await tester.runAsync(() async => Landscape(await createRenderer())))!;
    await tester.binding.setSurfaceSize(const Size(1000, 600));
    await tester.pumpWidget(App(landscape));
    await settle(tester);
    await settle(tester);
    expect(landscape.character.grounded, isTrue);
  }

  // The camera's direction to what it looks at.
  Vector3 view() => landscape.controls.target.clone().sub(landscape.camera.position).normalize();

  testWidgets('pushing the joystick up walks the character away from the camera', (tester) async {
    await start(tester);

    final from = landscape.character.position.clone();
    final look = view();
    final stick = await tester.startGesture(tester.getCenter(find.byType(Joystick)));

    await stick.moveBy(const Offset(0, -20));
    await stick.moveBy(const Offset(0, -50));

    for (var k = 0; k < 4; k++) {
      await settle(tester);
    }

    await stick.up();
    await settle(tester);

    final moved = landscape.character.position.clone().sub(from);

    // The camera starts behind the character along +z, so walking away from it goes toward -z.
    expect(moved.z, lessThan(-1));
    expect(moved.x.abs(), lessThan(0.5));
    expect(view().distanceTo(look), lessThan(0.01));
    expect(landscape.rockets, isEmpty);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('the Jump button makes the character jump', (tester) async {
    await start(tester);

    final from = landscape.character.position.y;
    final look = view();
    var peak = from;
    final button = await tester.startGesture(tester.getCenter(find.byType(TouchButton)));

    await settle(tester, () => peak = math.max(peak, landscape.character.position.y));
    await button.up();
    await settle(tester, () => peak = math.max(peak, landscape.character.position.y));

    expect(peak - from, greaterThan(0.5));
    expect(view().distanceTo(look), lessThan(0.01));
    expect(landscape.rockets, isEmpty);
    debugDefaultTargetPlatformOverride = null;
  });
}
