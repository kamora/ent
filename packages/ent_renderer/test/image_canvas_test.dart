import 'dart:typed_data';

import 'package:ent/ent.dart';
import 'package:ent_renderer/ent_renderer.dart';
import 'package:flutter_test/flutter_test.dart';

// A 4 × 2 image, every pixel different, with some alpha.
final _pixels = Uint8List.fromList([
  for (var i = 0; i < 8; i++) ...[i * 30, 255 - i * 30, (i * 70) % 256, 255 - i * 20],
]);

Uint8List _flipped(Uint8List pixels, int width, int height) {
  final out = Uint8List(pixels.length);
  final row = width * 4;

  for (var y = 0; y < height; y++) {
    out.setRange(y * row, (y + 1) * row, pixels, (height - 1 - y) * row);
  }

  return out;
}

Future<Map<String, Object?>> _export(Texture texture, [Map<String, Object?> options = const {}]) async {
  final mesh = Mesh(PlaneGeometry(), MeshBasicMaterial({'map': texture}));
  return (await GLTFExporter().parseAsync(mesh, options)) as Map<String, Object?>;
}

Uint8List _image(Map<String, Object?> gltf) {
  final images = gltf['images']! as List;
  final uri = (images.single as Map)['uri']! as String;
  return UriData.parse(uri).contentAsBytes();
}

void main() {
  setUp(() => FlutterPlatform.install(replace: true));

  tearDown(() {
    ImageUtils.platform = null;
    ImageUtils.canvas = null;
    Loader.platform = null;
  });

  test('install puts a FlutterImageCanvas in ImageUtils.canvas and keeps one already there', () {
    expect(ImageUtils.canvas, isA<FlutterImageCanvas>());

    final canvas = FlutterImageCanvas();
    ImageUtils.canvas = canvas;
    FlutterPlatform.install();
    expect(ImageUtils.canvas, same(canvas));
  });

  test('a texture is exported as a PNG of its pixels, turned over when flipY is set', () async {
    final texture = Texture(FlutterImage.fromPixels(4, 2, _pixels));
    final flipped = decodePng(_image(await _export(texture)))!;
    expect((flipped.width, flipped.height), (4, 2));
    expect(flipped.pixels, _flipped(_pixels, 4, 2));

    texture.flipY = false;
    final kept = decodePng(_image(await _export(texture)))!;
    expect(kept.pixels, _pixels);
  });

  test('a GLB holds the same PNG and loads back with the same pixels', () async {
    final texture = Texture(FlutterImage.fromPixels(4, 2, _pixels))..flipY = false;
    final glb = (await GLTFExporter().parseAsync(Mesh(PlaneGeometry(), MeshBasicMaterial({'map': texture})), {
      'binary': true,
    })) as ByteBuffer;
    final gltf = await GLTFLoader().parseAsync(glb, '');
    final mesh = gltf.scene!.children.single as Mesh;
    final image = ((mesh.material as MeshBasicMaterial).map!.image as FlutterImage);
    expect((image.width, image.height), (4, 2));
    expect(image.pixels, _pixels);
  });

  test('maxTextureSize scales the image as a canvas smooths it, colours weighted by alpha', () async {
    // maxTextureSize caps each side on its own, so the 4 × 2 image becomes 2 × 2, each pixel mixing two neighbours of
    // a row: a transparent red and an opaque blue give blue at half alpha, two greys their mean.
    final source = Uint8List.fromList([
      ...[255, 0, 0, 0], ...[0, 0, 255, 255], ...[10, 10, 10, 255], ...[30, 30, 30, 255], //
      ...[0, 0, 255, 255], ...[0, 0, 255, 255], ...[50, 50, 50, 255], ...[70, 70, 70, 255],
    ]);
    final texture = Texture(FlutterImage.fromPixels(4, 2, source))..flipY = false;
    final scaled = decodePng(_image(await _export(texture, {'maxTextureSize': 2})))!;
    expect((scaled.width, scaled.height), (2, 2));
    expect(scaled.pixels, [0, 0, 255, 128, 20, 20, 20, 255, 0, 0, 255, 255, 60, 60, 60, 255]);
  });

  test('a fully transparent pixel stays transparent black', () {
    final source = Uint8List.fromList([9, 9, 9, 0, 9, 9, 9, 0, 9, 9, 9, 0, 9, 9, 9, 0]);
    final canvas = FlutterImageCanvas();
    expect(canvas.getImageData(FlutterImage.fromPixels(2, 2, source), 1, 1), [0, 0, 0, 0]);
  });

  test('upscaling mixes neighbours and keeps the edges', () {
    final source = Uint8List.fromList([0, 0, 0, 255, 200, 100, 40, 255]);
    final scaled = FlutterImageCanvas().getImageData(FlutterImage.fromPixels(2, 1, source), 4, 1);

    // The four centres fall at -0.25, 0.25, 0.75 and 1.25 in source pixels: clamped, a quarter, three quarters, clamped.
    expect(scaled, [0, 0, 0, 255, 50, 25, 10, 255, 150, 75, 30, 255, 200, 100, 40, 255]);
  });

  test('upscaling mixes neighbours down the rows too', () {
    final source = Uint8List.fromList([0, 0, 0, 255, 200, 100, 40, 255]);
    expect(FlutterImageCanvas().getImageData(FlutterImage.fromPixels(1, 2, source), 1, 4), [
      ...[0, 0, 0, 255], ...[50, 25, 10, 255], ...[150, 75, 30, 255], ...[200, 100, 40, 255], //
    ]);
  });

  test('a JPEG or WebP is written as PNG, as a browser does for a type it lacks', () async {
    final canvas = FlutterImageCanvas();

    for (final type in ['image/jpeg', 'image/webp']) {
      final bytes = await canvas.toBlob(4, 2, _pixels, type);
      expect(isPng(bytes), isTrue, reason: type);
      expect(decodePng(bytes)!.pixels, _pixels, reason: type);
    }
  });

  test('createImage makes a FlutterImage the platform recognises', () {
    final image = FlutterImageCanvas().createImage(4, 2, _pixels);
    expect(ImageUtils.platform!.isImage(image), isTrue);
    expect(ImageUtils.platform!.getSize(image), (width: 4, height: 2, depth: 0));
    expect((image as FlutterImage).pixels, _pixels);
  });

  test('getImageData refuses what is not a loaded FlutterImage', () {
    final canvas = FlutterImageCanvas();
    expect(() => canvas.getImageData(Object(), 1, 1), throwsArgumentError);
    expect(() => canvas.getImageData(FlutterImage(), 1, 1), throwsStateError);
  });
}
