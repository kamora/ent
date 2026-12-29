import 'dart:convert';
import 'dart:math';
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

  // A smooth, opaque 16 × 16 gradient: lossy formats keep it within a few levels.
  final gradient = Uint8List.fromList([
    for (var y = 0; y < 16; y++)
      for (var x = 0; x < 16; x++) ...[x * 16, y * 16, 128, 255],
  ]);

  // Decodes [bytes] with Flutter's own decoder and returns the largest channel difference from [expected].
  Future<int> worst(WidgetTester tester, Uint8List bytes, Uint8List expected) async {
    final image = (await tester.runAsync(() => FlutterImage.decode(bytes)))!;
    expect((image.width, image.height), (16, 16));
    var worst = 0;

    for (var k = 0; k < expected.length; k++) {
      worst = max(worst, (image.pixels![k] - expected[k]).abs());
    }

    return worst;
  }

  testWidgets('a JPEG is a real JPEG, at quality 92 and over black', (tester) async {
    final canvas = FlutterImageCanvas();
    final jpeg = (await tester.runAsync(() => canvas.toBlob(16, 16, gradient, 'image/jpeg')))!;
    expect(jpeg.sublist(0, 3), [0xff, 0xd8, 0xff]);
    expect(await worst(tester, jpeg, gradient), lessThanOrEqualTo(6));

    // Half-transparent white over black is mid grey, opaque.
    final white = Uint8List.fromList([
      for (var i = 0; i < 256; i++) ...[255, 255, 255, 128],
    ]);
    final grey = Uint8List.fromList([
      for (var i = 0; i < 256; i++) ...[128, 128, 128, 255],
    ]);
    final flat = (await tester.runAsync(() => canvas.toBlob(16, 16, white, 'image/jpeg')))!;
    expect(await worst(tester, flat, grey), lessThanOrEqualTo(2));
  });

  testWidgets('a WebP is a real lossy WebP, at quality 80, alpha kept', (tester) async {
    final canvas = FlutterImageCanvas();
    final webp = (await tester.runAsync(() => canvas.toBlob(16, 16, gradient, 'image/webp')))!;
    expect(ascii.decode(webp.sublist(0, 4)), 'RIFF');
    expect(ascii.decode(webp.sublist(8, 16)), 'WEBPVP8 ');

    // Chrome's own WebP of this gradient at quality 0.8 is off by 16 at worst too (chroma is kept at half size).
    expect(await worst(tester, webp, gradient), lessThanOrEqualTo(16));

    final clear = Uint8List.fromList([
      for (var i = 0; i < 256; i++) ...[200, 100, 50, 128],
    ]);
    final translucent = (await tester.runAsync(() => canvas.toBlob(16, 16, clear, 'image/webp')))!;
    expect(await worst(tester, translucent, clear), lessThanOrEqualTo(3));
  });

  test('any other type is written as PNG, as a browser does for a type it lacks', () async {
    final bytes = await FlutterImageCanvas().toBlob(4, 2, _pixels, 'image/bmp');
    expect(isPng(bytes), isTrue);
    expect(decodePng(bytes)!.pixels, _pixels);
  });

  testWidgets('a texture asking for JPEG is exported as one and loads back', (tester) async {
    final texture = Texture(FlutterImage.fromPixels(16, 16, gradient))
      ..flipY = false
      ..userData['mimeType'] = 'image/jpeg';
    final gltf = (await tester.runAsync(() => _export(texture)))!;
    final uri = ((gltf['images']! as List).single as Map)['uri']! as String;
    expect(uri, startsWith('data:image/jpeg;base64,'));
    expect(await worst(tester, UriData.parse(uri).contentAsBytes(), gradient), lessThanOrEqualTo(6));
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
