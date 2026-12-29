// A texture updated every frame, as a skeleton's bones are, rendered offscreen by Impeller under `flutter test
// --enable-impeller --enable-flutter-gpu`: each frame shows the texture's latest contents, also with frames still in
// flight, and the GPU textures its uploads replace are recycled rather than created anew each frame.
//
// The renderer gives a replaced texture back for reuse only once the frames that may read it are finished. Here that
// wait is not what keeps the frames in flight right: Impeller queues an upload behind the frames submitted before
// it, so the test passes without the wait too. The wait is for backends that might not.
@Timeout(Duration(minutes: 2))
library;

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:ent_flutter/ent_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

// The colour at the middle of the frame [renderer] has drawn, once the GPU has finished it.
Future<List<int>> middle(FlutterGpuRenderer renderer) async {
  final image = renderer.texture!.asImage();
  await renderer.idle();
  final rgba = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  final i = (image.height ~/ 2 * image.width + image.width ~/ 2) * 4;
  return [rgba.getUint8(i), rgba.getUint8(i + 1), rgba.getUint8(i + 2)];
}

void main() {
  late FlutterGpuRenderer renderer;

  setUp(() async {
    renderer = await FlutterGpuRenderer.create()
      ..setSize(32, 32);
  });

  tearDown(() => renderer.dispose());

  // A plane filling the view, showing [texture] unlit.
  (Scene, Camera) view(Texture texture) {
    final scene = Scene()..add(Mesh(PlaneGeometry(2, 2), MeshBasicMaterial({'map': texture})));
    return (scene, OrthographicCamera(-1, 1, 1, -1, 0.1, 10)..position.z = 1);
  }

  // The colours the texture takes, frame after frame.
  const colours = [
    [255, 0, 0],
    [0, 255, 0],
    [0, 0, 255],
    [255, 255, 0],
  ];

  test(
    'a texture updated every frame shows its latest contents each frame, and its GPU textures are recycled',
    () async {
      final data = Uint8List(4 * 4 * 4);
      final texture = DataTexture(data, 4, 4);
      final (scene, camera) = view(texture);
      final before = renderer.texturesCreated;

      for (var frame = 0; frame < 24; frame++) {
        final [r, g, b] = colours[frame % colours.length];
        for (var i = 0; i < data.length; i += 4) {
          data
            ..[i] = r
            ..[i + 1] = g
            ..[i + 2] = b
            ..[i + 3] = 255;
        }

        texture.needsUpdate = true;
        renderer.render(scene, camera);
        expect(await middle(renderer), [r, g, b], reason: 'frame $frame');
      }

      // Each upload replaces the texture before it, which is free again once its frame is finished: a few at most
      // (4 when written, with the renderer's own), where creating a texture for each upload makes 24 and more.
      expect(renderer.texturesCreated - before, lessThanOrEqualTo(8));
    },
  );

  test('many small textures of one shape updated every frame, as a crowd\'s bones, are all recycled', () async {
    final scene = Scene();
    final textures = [
      for (var i = 0; i < 24; i++)
        DataTexture(Float32List(4 * 4 * 4)..fillRange(0, 64, 1), 4, 4, RGBAFormat, FloatType),
    ];
    for (final (i, texture) in textures.indexed) {
      scene.add(Mesh(PlaneGeometry(0.1, 0.1), MeshBasicMaterial({'map': texture}))..position.x = i / 12 - 1);
    }

    final camera = OrthographicCamera(-1, 1, 1, -1, 0.1, 10)..position.z = 1;
    final before = renderer.texturesCreated;

    for (var frame = 0; frame < 16; frame++) {
      for (final texture in textures) {
        texture.needsUpdate = true;
      }

      renderer.render(scene, camera);
      await renderer.idle();
    }

    // The first frame creates one texture each, and their replacements a few more each while frames are in flight;
    // with spares for only 8 of them, each frame would create 16 more (well over 200 in all).
    expect(renderer.texturesCreated - before, lessThanOrEqualTo(24 * 3));
  });

  // The colours at the middles of the texels of a [columns]×[rows] texture filling the frame, row 0 the bottom one.
  Future<List<List<int>>> texels(int columns, int rows) async {
    final image = renderer.texture!.asImage();
    await renderer.idle();
    final rgba = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    return [
      for (var row = 0; row < rows; row++)
        for (var column = 0; column < columns; column++)
          () {
            final x = (column + 0.5) * image.width ~/ columns;
            final y = (rows - row - 0.5) * image.height ~/ rows;
            final i = (y * image.width + x) * 4;
            return [rgba.getUint8(i), rgba.getUint8(i + 1), rgba.getUint8(i + 2)];
          }(),
    ];
  }

  test('an upload leaves the data of a flipped texture as it was, frame after frame', () async {
    // Red over blue, bytes and floats.
    for (final data in <List<num>>[
      Uint8List.fromList([
        for (var i = 0; i < 4; i++) ...[0, 0, 255, 255],
        for (var i = 0; i < 4; i++) ...[255, 0, 0, 255],
      ]),
      Float32List.fromList([
        for (var i = 0; i < 4; i++) ...[0, 0, 1, 1],
        for (var i = 0; i < 4; i++) ...[1, 0, 0, 1],
      ]),
    ]) {
      final texture = DataTexture(data, 4, 2, RGBAFormat, data is Uint8List ? UnsignedByteType : FloatType)
        ..flipY = true;
      final (scene, camera) = view(texture);
      final copy = [...data];

      for (var frame = 0; frame < 3; frame++) {
        texture.needsUpdate = true;
        renderer.render(scene, camera);
        expect(data, copy, reason: '${data.runtimeType}, frame $frame');

        // Flipped, the red row is at the bottom.
        expect(await texels(1, 2), [
          [255, 0, 0],
          [0, 0, 255],
        ], reason: '${data.runtimeType}, frame $frame');
      }
    }
  });

  test('data shorter than its texture reads as zero where it is missing', () async {
    // Three of four texels: the fourth is (0, 0, 0, 0), black where drawn opaque.
    final data = Uint8List.fromList([255, 0, 0, 255, 0, 255, 0, 255, 0, 0, 255, 255]);
    final texture = DataTexture(data, 2, 2)..needsUpdate = true;
    final (scene, camera) = view(texture);

    renderer.render(scene, camera);
    expect(await texels(2, 2), [
      [255, 0, 0],
      [0, 255, 0],
      [0, 0, 255],
      [0, 0, 0],
    ]);
  });

  test('rows padded to unpackAlignment are read without their padding', () async {
    // 3 texels a row are 12 bytes, padded to 16 by an alignment of 8; the padding is grey, which no texel is.
    final data = Uint8List.fromList([
      ...[255, 0, 0, 255, 0, 255, 0, 255, 0, 0, 255, 255, 128, 128, 128, 128],
      ...[255, 255, 255, 255, 0, 0, 0, 255, 255, 255, 0, 255, 128, 128, 128, 128],
    ]);
    final texture = DataTexture(data, 3, 2)
      ..unpackAlignment = 8
      ..needsUpdate = true;
    final (scene, camera) = view(texture);

    renderer.render(scene, camera);
    expect(await texels(3, 2), [
      [255, 0, 0],
      [0, 255, 0],
      [0, 0, 255],
      [255, 255, 255],
      [0, 0, 0],
      [255, 255, 0],
    ]);
  });

  test('with frames still in flight, each frame shows the contents it was drawn with', () async {
    final data = Uint8List(4 * 4 * 4);
    final texture = DataTexture(data, 4, 4);
    final (scene, camera) = view(texture);

    // Four frames drawn without waiting, each into a target of its own with its own colour, read only after all four.
    final targets = <RenderTarget>[];
    for (var frame = 0; frame < colours.length; frame++) {
      final [r, g, b] = colours[frame];
      for (var i = 0; i < data.length; i += 4) {
        data
          ..[i] = r
          ..[i + 1] = g
          ..[i + 2] = b
          ..[i + 3] = 255;
      }

      texture.needsUpdate = true;
      final target = RenderTarget(32, 32);
      renderer
        ..setRenderTarget(target)
        ..render(scene, camera)
        ..setRenderTarget(null);
      targets.add(target);
    }

    final pixel = Uint8List(4);
    for (final (frame, target) in targets.indexed) {
      await renderer.readRenderTargetPixels(target, 16, 16, 1, 1, pixel);
      expect(pixel.sublist(0, 3), colours[frame], reason: 'frame $frame');
    }
  });
}
