// Checks of the renderer's quality levels under `flutter test --enable-impeller --enable-flutter-gpu`: what medium
// and low draw differently from high, frame by frame, and how EntView shows a frame drawn at a lower pixel ratio.

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ent_flutter/ent_flutter.dart';

const tick = Duration(milliseconds: 16);

// Looks down -z at the [-1, 1] square: pixel (x, y) of a 64×64 frame covers x/32 - 1, 1 - y/32.
OrthographicCamera ortho() {
  return OrthographicCamera(-1, 1, 1, -1, 0.1, 10)..position.set(0, 0, 5);
}

Future<(int, int, Uint8List)> frame(FlutterGpuRenderer renderer, Object3D scene, Camera camera) async {
  renderer.render(scene, camera);
  final image = renderer.texture!.asImage();
  await renderer.idle();
  final rgba = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  return (image.width, image.height, rgba!.buffer.asUint8List());
}

// A 2 × 2 plane facing the camera, with [material], lit from the upper right.
Scene lit(Material material) {
  final light = DirectionalLight(0xffffff, 2)..position.set(1, 1, 2);
  return Scene()
    ..add(Mesh(PlaneGeometry(2, 2), material))
    ..add(light)
    ..add(AmbientLight(0xffffff, 0.2));
}

void main() {
  late FlutterGpuRenderer renderer;

  setUp(() async {
    renderer = await FlutterGpuRenderer.create()
      ..setSize(64, 64)
      ..setClearColor(0x336699);
  });

  tearDown(() => renderer.dispose());

  test('below high, a MeshStandardMaterial draws as a MeshLambertMaterial of its color and emissive', () async {
    final lambert = lit(MeshLambertMaterial({'color': 0x80c040, 'emissive': 0x102030}));
    final standard = lit(
      MeshStandardMaterial({'color': 0x80c040, 'emissive': 0x102030, 'roughness': 0.2, 'metalness': 0.5}),
    );
    final (_, _, expected) = await frame(renderer, lambert, ortho());
    final (_, _, shiny) = await frame(renderer, standard, ortho());
    expect(shiny, isNot(expected), reason: 'at high, the standard material shines');

    for (final quality in [Quality.medium, Quality.low]) {
      renderer.quality = quality;
      final (_, _, drawn) = await frame(renderer, standard, ortho());
      expect(drawn, expected, reason: '$quality');
    }

    // Changes to the material reach its stand-in at the next draw.
    ((standard.children.first as Mesh).material as MeshStandardMaterial).color.setHex(0x2040c0);
    ((lambert.children.first as Mesh).material as MeshLambertMaterial).color.setHex(0x2040c0);
    renderer.quality = Quality.high;
    final (_, _, blue) = await frame(renderer, lambert, ortho());
    renderer.quality = Quality.medium;
    final (_, _, drawn) = await frame(renderer, standard, ortho());
    expect(drawn, blue);
  });

  test('below high, transmission is dropped: a transmissive material draws as its lambert stand-in', () async {
    final lambert = lit(MeshLambertMaterial({'color': 0x80c040}));
    final glass = lit(MeshPhysicalMaterial({'color': 0x80c040, 'transmission': 1, 'roughness': 0.3}));
    final (_, _, expected) = await frame(renderer, lambert, ortho());
    final (_, _, clear) = await frame(renderer, glass, ortho());
    expect(clear, isNot(expected), reason: 'at high, the background shows through');

    renderer.quality = Quality.medium;
    final (_, _, drawn) = await frame(renderer, glass, ortho());
    expect(drawn, expected);
  });

  test('a physical variant whose lambert stand-in is not registered draws as at high, with one warning', () async {
    final messages = <String>[];
    setConsoleFunction((type, message, params) => messages.add(message));
    addTearDown(() => setConsoleFunction(null));

    // The test registry has "physical emissive_map normal_map" but not "lambert emissive_map normal_map".
    final texture = DataTexture(Uint8List.fromList([128, 128, 255, 255]), 1, 1)..needsUpdate = true;
    final scene = lit(MeshStandardMaterial({'color': 0x80c040, 'emissiveMap': texture, 'normalMap': texture}));
    final (_, _, high) = await frame(renderer, scene, ortho());
    renderer.quality = Quality.medium;
    final (_, _, first) = await frame(renderer, scene, ortho());
    final (_, _, second) = await frame(renderer, scene, ortho());
    expect(first, high);
    expect(second, high);
    expect(messages.where((m) => m.contains('"lambert emissive_map normal_map" is not registered')), hasLength(1));
  });

  test('medium and low draw at a pixel ratio of at most 1; getPixelRatio keeps the one set', () async {
    renderer
      ..setPixelRatio(2)
      ..setSize(40, 20);

    for (final (quality, width, height) in [
      (Quality.high, 80, 40),
      (Quality.medium, 40, 20),
      (Quality.low, 40, 20),
      (Quality.high, 80, 40),
    ]) {
      renderer.quality = quality;
      final (w, h, _) = await frame(renderer, Scene(), ortho());
      expect([w, h], [width, height], reason: '$quality');
      expect(renderer.getPixelRatio(), 2);
      expect(renderer.drawingPixelRatio, width / 40);
    }

    // A ratio under 1 is kept.
    renderer
      ..setPixelRatio(0.5)
      ..quality = Quality.medium;
    final (w, h, _) = await frame(renderer, Scene(), ortho());
    expect([w, h], [20, 10]);
  });

  test('low draws no shadows, as with shadowMap.enabled off; medium keeps them', () async {
    renderer.shadowMap.enabled = true;

    // A box high above a plane, lit from the right, so its shadow falls to the left of it.
    final light = DirectionalLight(0xffffff, 2)
      ..position.set(2, 0, 5)
      ..castShadow = true;
    final scene = Scene()
      ..add(Mesh(PlaneGeometry(2, 2), MeshLambertMaterial({'color': 0xffffff}))..receiveShadow = true)
      ..add(
        Mesh(BoxGeometry(0.4, 0.4, 0.4), MeshLambertMaterial({'color': 0xff0000}))
          ..position.z = 1.5
          ..castShadow = true,
      )
      ..add(light)
      ..add(AmbientLight(0xffffff, 0.3));

    // Pixel (13, 32) lies in the shadow, at x = -0.6.
    int shade(Uint8List rgba) {
      return rgba[(32 * 64 + 13) * 4];
    }

    renderer.quality = Quality.medium;
    final (_, _, medium) = await frame(renderer, scene, ortho());
    renderer.quality = Quality.low;
    final (_, _, low) = await frame(renderer, scene, ortho());
    renderer
      ..quality = Quality.medium
      ..shadowMap.enabled = false;
    final (_, _, unshadowed) = await frame(renderer, scene, ortho());

    expect(shade(medium), lessThan(shade(low) - 40), reason: 'the shadow darkens the plane at medium');
    expect(low, unshadowed);
    expect(renderer.shadowMap.enabled, isFalse);
  });

  // Pumps EntView frames [ms] apart until [done], at most [limit] of them; returns the quality each frame was drawn at,
  // as onFrame saw it, and whether the cover was up after each.
  Future<(List<Quality>, List<bool>)> round(
    WidgetTester tester,
    int ms,
    bool Function() done, {
    Widget? cover,
    ValueChanged<Quality>? chosen,
    int limit = 40,
  }) async {
    tester.view
      ..physicalSize = const Size(64, 64)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final levels = <Quality>[];
    final covered = <bool>[];
    final scene = Scene()..add(Mesh(PlaneGeometry(2, 2), MeshBasicMaterial({'color': 0x80c040})));
    await tester.pumpWidget(
      EntView(
        renderer: renderer,
        scene: scene,
        camera: ortho(),
        cover: cover,
        onQualityChosen: chosen,
        onFrame: (_) => levels.add(renderer.quality),
      ),
    );

    for (var i = 0; i < limit && !done(); i++) {
      await tester.pump(Duration(milliseconds: ms));
      covered.add(
        find.byType(ColoredBox).evaluate().isNotEmpty || find.byKey(const Key('cover')).evaluate().isNotEmpty,
      );
    }

    return (levels, covered);
  }

  testWidgets('EntView with autoQuality runs real frames at medium, then high, under a black cover, and keeps high', (
    tester,
  ) async {
    renderer.autoQuality = true;
    final chosen = <Quality>[];
    final (levels, covered) = await round(tester, 16, () => chosen.isNotEmpty, chosen: chosen.add);
    expect(chosen, [Quality.high]);
    expect(renderer.quality, Quality.high);

    // onFrame runs in the round: at each level a first frame and two warm ones, then three that fit, measured by the
    // start of the frame after them, which is drawn at the next level; the last is the first frame of play.
    expect(levels, [...List.filled(5, Quality.medium), ...List.filled(5, Quality.high), Quality.high]);
    expect(covered.sublist(0, 10), everyElement(isTrue));

    await tester.pump(tick);
    expect(find.byType(ColoredBox), findsNothing, reason: 'the cover is gone once the level is chosen');
    expect(chosen, [Quality.high], reason: 'the round runs once');
  });

  testWidgets('EntView with autoQuality chooses low when medium frames come too slowly, under the app\'s cover', (
    tester,
  ) async {
    renderer.autoQuality = true;
    final chosen = <Quality>[];
    final cover = Container(key: const Key('cover'));
    final (levels, covered) = await round(tester, 100, () => chosen.isNotEmpty, chosen: chosen.add, cover: cover);
    expect(chosen, [Quality.low]);
    expect(renderer.quality, Quality.low);
    expect(levels, [...List.filled(5, Quality.medium), Quality.low], reason: 'high is never tried');
    expect(covered.sublist(0, 5), everyElement(isTrue));
    expect(find.byType(ColoredBox), findsNothing, reason: 'the app\'s cover replaces the black one');

    await tester.pump(tick);
    expect(find.byKey(const Key('cover')), findsNothing);
  });

  testWidgets('EntView without autoQuality runs no round and shows no cover', (tester) async {
    final chosen = <Quality>[];
    final (levels, covered) = await round(tester, 100, () => false, chosen: chosen.add, limit: 8);
    expect(chosen, isEmpty);
    expect(levels, List.filled(8, Quality.high));
    expect(covered, everyElement(isFalse));
  });

  testWidgets('EntView shows a frame drawn below the device ratio scaled up and smoothed, and follows a change', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(300, 150)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final camera = ortho();
    final composer = EffectComposer(renderer)
      ..addPass(RenderPass(Scene(), camera))
      ..addPass(OutputPass());
    addTearDown(composer.dispose);
    renderer.quality = Quality.medium;
    await tester.pumpWidget(EntView(renderer: renderer, scene: Scene(), camera: camera, composer: composer));

    for (var i = 0; i < 2; i++) {
      await tester.pump(tick);
    }

    RawImage image() {
      return tester.widget<RawImage>(find.byType(RawImage));
    }

    expect(renderer.getDrawingBufferSize(Vector2()).toArray(), [100, 50]);
    expect([composer.renderTarget1.width, composer.renderTarget1.height], [100, 50]);
    expect([image().image!.width, image().image!.height, image().scale], [100, 50, 1]);
    expect(image().filterQuality, FilterQuality.low);
    expect(tester.getSize(find.byType(RawImage)), const Size(100, 50));

    // Back to high while the view runs: the next frames are drawn at the device's ratio, unsmoothed.
    renderer.quality = Quality.high;

    for (var i = 0; i < 3; i++) {
      await tester.pump(tick);
    }

    expect(renderer.getDrawingBufferSize(Vector2()).toArray(), [300, 150]);
    expect([composer.renderTarget1.width, composer.renderTarget1.height], [300, 150]);
    expect([image().image!.width, image().image!.height, image().scale], [300, 150, 3]);
    expect(image().filterQuality, FilterQuality.none);
  });

  test('renderScale draws fewer pixels at any quality, from 0.25 to 1', () {
    renderer
      ..setPixelRatio(2)
      ..setSize(200, 100)
      ..renderScale = 0.5;
    expect(renderer.getDrawingBufferSize(Vector2()).toArray(), [200, 100]);
    renderer.quality = Quality.medium;
    expect(renderer.drawingPixelRatio, 0.5);
    expect(renderer.getDrawingBufferSize(Vector2()).toArray(), [100, 50]);
    renderer.renderScale = 0.1;
    expect(renderer.renderScale, 0.25);
    renderer.renderScale = 3;
    expect(renderer.renderScale, 1);
    expect(renderer.getDrawingBufferSize(Vector2()).toArray(), [200, 100]);
  });

  testWidgets('EntView shows a frame drawn at a render scale below 1 scaled up and smoothed, and follows a change', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(400, 200)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final camera = ortho();
    final composer = EffectComposer(renderer)
      ..addPass(RenderPass(Scene(), camera))
      ..addPass(OutputPass());
    addTearDown(composer.dispose);
    renderer.renderScale = 0.5;
    await tester.pumpWidget(EntView(renderer: renderer, scene: Scene(), camera: camera, composer: composer));

    for (var i = 0; i < 2; i++) {
      await tester.pump(tick);
    }

    RawImage image() {
      return tester.widget<RawImage>(find.byType(RawImage));
    }

    expect(renderer.getDrawingBufferSize(Vector2()).toArray(), [200, 100]);
    expect([composer.renderTarget1.width, composer.renderTarget1.height], [200, 100]);
    expect([image().image!.width, image().image!.height, image().scale], [200, 100, 0.5]);
    expect(image().filterQuality, FilterQuality.low);
    expect(tester.getSize(find.byType(RawImage)), const Size(400, 200));

    // Every pixel again while the view runs.
    renderer.renderScale = 1;

    for (var i = 0; i < 3; i++) {
      await tester.pump(tick);
    }

    expect(renderer.getDrawingBufferSize(Vector2()).toArray(), [400, 200]);
    expect([composer.renderTarget1.width, composer.renderTarget1.height], [400, 200]);
    expect([image().image!.width, image().image!.height, image().scale], [400, 200, 1]);
    expect(image().filterQuality, FilterQuality.none);
  });

  testWidgets('EntView with dynamicResolution lowers the render scale while frames run late, and leaves it without', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(400, 200)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(EntView(renderer: renderer, scene: Scene(), camera: ortho()));

    // Frames 40 ms apart, for 3 seconds: without dynamic scaling the frame stays whole.
    for (var i = 0; i < 75; i++) {
      await tester.pump(const Duration(milliseconds: 40));
    }

    expect(renderer.renderScale, 1);
    renderer.dynamicResolution = true;

    // 5 seconds: each step down waits for its change to settle and for a window of frames after it.
    for (var i = 0; i < 125; i++) {
      await tester.pump(const Duration(milliseconds: 40));
    }

    expect(renderer.renderScale, lessThan(0.9));
    expect(renderer.renderScale, greaterThanOrEqualTo(renderer.lowestScale));
    await tester.pump(const Duration(milliseconds: 40));
    final drawn = renderer.getDrawingBufferSize(Vector2()).toArray();
    expect(drawn[0], (400 * renderer.renderScale).floorToDouble());
  });
}
