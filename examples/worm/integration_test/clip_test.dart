// Records clips for the website, 30 frames a second, written as PNGs to clip_worm/ and clip_cube/ in the app's
// temporary directory, for `ffmpeg` to turn into GIFs. Each clip loops without a seam: the worm's 2 s wiggle twice,
// the cube a quarter turn, after which it looks as it started.
//
// flutter test integration_test/clip_test.dart -d macos --enable-flutter-gpu

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:ent_example/getting_started.dart';
import 'package:ent_example/main.dart';
import 'package:ent_flutter/ent_flutter.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

const width = 640;

const height = 400;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(FlutterPlatform.install);

  /// Renders [count] frames of [scene] through [camera], calling [at] with each frame's time first.
  Future<void> record(
    WidgetTester tester,
    FlutterGpuRenderer renderer,
    Object3D scene,
    PerspectiveCamera camera,
    String name,
    int count,
    void Function(double time) at,
  ) async {
    renderer.setSize(width.toDouble(), height.toDouble());
    camera
      ..aspect = width / height
      ..updateProjectionMatrix();
    final directory = Directory('${Directory.systemTemp.path}/$name');
    if (directory.existsSync()) {
      directory.deleteSync(recursive: true);
    }

    directory.createSync();

    for (var n = 0; n < count; n++) {
      at(n / 30);
      renderer.render(scene, camera);
      final png = await tester.runAsync(() => renderer.texture!.asImage().toByteData(format: ui.ImageByteFormat.png));
      File('${directory.path}/${'$n'.padLeft(3, '0')}.png').writeAsBytesSync(png!.buffer.asUint8List());
    }

    expect(directory.listSync(), hasLength(count));
  }

  testWidgets('the worm wiggling', (tester) async {
    final viewer = Viewer(await FlutterGpuRenderer.create());
    final data = (await tester.runAsync(() => rootBundle.load('assets/worm.glb')))!.buffer;
    await tester.runAsync(() => viewer.load(data));
    await record(tester, viewer.renderer, viewer.scene, viewer.camera, 'clip_worm', 120, (time) {
      viewer.mixer.setTime(time % 2);
    });
    viewer.dispose();
  });

  testWidgets('the getting-started cube turning', (tester) async {
    final renderer = await FlutterGpuRenderer.create();
    final demo = GettingStarted();
    await record(tester, renderer, demo.scene, demo.camera, 'clip_cube', 47, (time) {
      demo.cube.rotation.y = time * math.pi / 2 / (47 / 30);
    });
  });
}
