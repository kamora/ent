import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:ent/ent.dart';

// Exports the scenes of fixtures/values/gltf_exporter.json with the Dart GLTFExporter and compares the output with the
// reference GLTFExporter's in the same file (`node tool/reference/js/gltf_exporter.mjs`). Each scene is read from the
// JSON the reference wrote with ObjectLoader, as the reference script does before exporting, so both export the same
// objects. The glTF JSON must match, numbers within 1e-9 of each other; buffers and GLB binary chunks byte for byte;
// the warnings in order, without the engine name that starts them. Expected differences: the generator names the
// engine's exporter, and a GLB's JSON chunk differs in length (Dart writes `1.0` where JavaScript writes `1`), so the
// GLB's total length and JSON chunk length are not compared.

// The engine name that starts a message or the generator: `ENT.` here, the reference's own in the fixture.
final _prefix = RegExp(r'^[A-Z]+\.');

// Compares [actual] with the reference's [expected] JSON value at [path].
void same(Object? actual, Object? expected, String path) {
  if (expected is num) {
    expect(actual, isA<num>(), reason: path);
    final a = (actual! as num).toDouble();
    final b = expected.toDouble();
    expect((a - b).abs() <= 1e-9 * [1.0, a.abs(), b.abs()].reduce(math.max), isTrue, reason: '$path: $a, expected $b');
    return;
  }

  if (expected is Map) {
    expect(actual, isA<Map<Object?, Object?>>(), reason: path);
    final map = actual! as Map;
    expect(map.keys.toSet(), expected.keys.toSet(), reason: '$path keys');

    for (final key in expected.keys) {
      same(map[key], expected[key], '$path.$key');
    }

    return;
  }

  if (expected is List) {
    expect(actual, isA<List<Object?>>(), reason: path);
    final list = actual! as List;
    expect(list.length, expected.length, reason: '$path length');

    for (var i = 0; i < expected.length; i++) {
      same(list[i], expected[i], '$path[$i]');
    }

    return;
  }

  expect(actual, expected, reason: path);
}

// A warning as the reference script records it: its text, then each extra argument, a string as it is and anything
// else as `<Type>`; a [DataImage] is a plain object there.
String warning(String message, List<Object?> params) {
  return [
    message.replaceFirst(_prefix, ''),
    for (final p in params)
      if (p is String) p else if (p is DataImage) '<Object>' else '<${p.runtimeType}>',
  ].join(' ');
}

// The files of `file` cases have their buffers in data URIs, as Node's fetch serves them.
class _Loader extends LoaderPlatform {
  @override
  Future<LoaderResponse> fetch(LoaderRequest request) async {
    return LoaderResponse(status: 200, url: request.url, data: UriData.parse(request.url).contentAsBytes());
  }

  @override
  LoaderImage createImage() => throw UnimplementedError('the exported files have no images');
}

// The canvas the exporter draws on, the stand-in the reference script gives the reference exporter: drawImage scales
// by the nearest pixel, and an encoded image is "RAW" (width and height as little-endian 32-bit numbers, then the RGBA
// bytes), so the comparison covers what the exporter does with pixels, not an image codec.
class _Image {
  _Image(this.width, this.height, this.pixels);

  final int width;
  final int height;
  final Uint8List pixels;
}

class _ImagePlatform implements ImagePlatform {
  @override
  bool isImage(Object image) => image is _Image;

  @override
  String getDataURL(Object image, String type) => throw UnimplementedError('not used by the exporter');

  @override
  Object sRGBToLinear(Object image) => throw UnimplementedError('not used by the exporter');

  @override
  ImageSize? getSize(Object image) {
    if (image is _Image) {
      return (width: image.width, height: image.height, depth: 0);
    }

    return null;
  }
}

class _Canvas implements ImageCanvas {
  @override
  Uint8List getImageData(Object image, int width, int height) {
    final source = image as _Image;
    final pixels = Uint8List(width * height * 4);

    for (var y = 0; y < height; y++) {
      final sy = ((y + 0.5) * source.height / height).floor();

      for (var x = 0; x < width; x++) {
        final sx = ((x + 0.5) * source.width / width).floor();
        pixels.setRange((y * width + x) * 4, (y * width + x) * 4 + 4, source.pixels, (sy * source.width + sx) * 4);
      }
    }

    return pixels;
  }

  @override
  Object createImage(int width, int height, Uint8List pixels) => _Image(width, height, pixels);

  @override
  Future<Uint8List> toBlob(int width, int height, Uint8List pixels, [String type = 'image/png']) async {
    final header = ByteData(8)
      ..setUint32(0, width, Endian.little)
      ..setUint32(4, height, Endian.little);
    return Uint8List.fromList([...header.buffer.asUint8List(), ...pixels]);
  }
}

// The plugin of `plugin` cases, the reference script's Marker: it marks every named node with an extension, every mesh
// and material with extras, and records the hooks it was called with in the root's extras.
class _Marker extends GLTFExporterPlugin {
  _Marker(this.writer);

  final GLTFWriter writer;
  final calls = <String>[];

  @override
  String get name => 'EXT_marker';

  @override
  void beforeParse(List<Object3D> input) {
    calls.add('before ${input.length}');
  }

  @override
  void writeNode(Object3D object, Map<String, Object?> nodeDef) {
    calls.add('node ${object.name}');

    if (object.name.isEmpty) {
      return;
    }

    final extensions = (nodeDef['extensions'] ??= <String, Object?>{}) as Map<String, Object?>;
    extensions[name] = {'name': object.name};
    writer.extensionsUsed[name] = true;
  }

  @override
  void writeMesh(Object3D mesh, Map<String, Object?> meshDef) {
    calls.add('mesh ${mesh.name}');
    meshDef['extras'] = {...?meshDef['extras'] as Map?, 'marked': true};
  }

  @override
  Future<void> writeMaterialAsync(Material material, Map<String, Object?> materialDef) async {
    calls.add('material ${material.name}');
    materialDef['extras'] = {...?materialDef['extras'] as Map?, 'type': material.type};
  }

  @override
  void afterParse(List<Object3D> input) {
    calls.add('after ${input.length}');
    writer.json['extras'] = {'calls': calls};
  }
}

// Attaches the images, textures and material values of [after] to [scene], as the reference script does.
void texture(Object3D scene, Map<String, Object?> after) {
  final images = <String, Object>{};

  for (final MapEntry(:key, :value) in ((after['images'] as Map?) ?? const {}).entries) {
    final spec = value as Map;

    if (spec['data'] != null) {
      images[key as String] = DataImage(
        data: Uint8List.fromList((spec['data'] as List).cast<int>()),
        width: spec['width'] as int,
        height: spec['height'] as int,
      );
    } else {
      images[key as String] = _Image(
        spec['width'] as int,
        spec['height'] as int,
        Uint8List.fromList((spec['pixels'] as List).cast<int>()),
      );
    }
  }

  final textures = <String, Texture>{};

  for (final MapEntry(:key, :value) in ((after['textures'] as Map?) ?? const {}).entries) {
    final spec = (value as Map).cast<String, Object?>();
    final image = images[spec['image']]!;
    final Texture map;

    if (image is DataImage) {
      map = DataTexture(image.data, image.width!, image.height!);
    } else {
      map = Texture(image);
    }

    List<num> numbers(Object? list) => (list! as List).cast<num>();

    if (spec['name'] != null) {
      map.name = spec['name']! as String;
    }

    if (spec['flipY'] != null) {
      map.flipY = spec['flipY']! as bool;
    }

    if (spec['colorSpace'] != null) {
      map.colorSpace = spec['colorSpace']! as String;
    }

    if (spec['offset'] != null) {
      map.offset.fromArray(numbers(spec['offset']));
    }

    if (spec['repeat'] != null) {
      map.repeat.fromArray(numbers(spec['repeat']));
    }

    if (spec['rotation'] != null) {
      map.rotation = (spec['rotation']! as num).toDouble();
    }

    if (spec['wrapS'] != null) {
      map.wrapS = spec['wrapS']! as int;
    }

    if (spec['wrapT'] != null) {
      map.wrapT = spec['wrapT']! as int;
    }

    if (spec['magFilter'] != null) {
      map.magFilter = spec['magFilter']! as int;
    }

    if (spec['minFilter'] != null) {
      map.minFilter = spec['minFilter']! as int;
    }

    if (spec['channel'] != null) {
      map.channel = spec['channel']! as int;
    }

    if (spec['mimeType'] != null) {
      map.userData['mimeType'] = spec['mimeType'];
    }

    textures[key as String] = map;
  }

  for (final each in (after['maps'] as List?) ?? const []) {
    final spec = each as Map;
    final mesh = scene.getObjectByName(spec['object'] as String)! as Mesh;
    (mesh.material! as Material).setValues({spec['slot'] as String: textures[spec['texture']]});
  }

  for (final each in (after['materials'] as List?) ?? const []) {
    final spec = each as Map;
    final material = (scene.getObjectByName(spec['object'] as String)! as Mesh).material! as Material;

    for (final MapEntry(:key, :value) in (spec['values'] as Map).entries) {
      if (value is List) {
        (material[key as String]! as Vector2).fromArray(value.cast<num>());
      } else {
        material.setValues({key as String: (value as num).toDouble()});
      }
    }
  }
}

void main() {
  final root = Directory.current.uri.resolve('../../');
  final fixture = jsonDecode(
    File.fromUri(root.resolve('fixtures/values/gltf_exporter.json')).readAsStringSync(),
  ) as Map<String, Object?>;
  final scenes = fixture['scenes']! as Map<String, Object?>;

  setUpAll(() {
    ImageUtils.platform = _ImagePlatform();
    ImageUtils.canvas = _Canvas();
    Loader.platform = _Loader();
  });

  tearDownAll(() {
    ImageUtils.platform = null;
    ImageUtils.canvas = null;
    Loader.platform = null;
  });

  for (final entry in fixture['cases']! as List<Object?>) {
    final spec = entry! as Map<String, Object?>;

    test(spec['name'], () async {
      final Object3D scene;
      final List<AnimationClip> clips;

      if (spec['file'] != null) {
        final bytes = File.fromUri(root.resolve('fixtures/gltf/${spec['file']}')).readAsBytesSync();
        final gltf = await GLTFLoader().parseAsync(bytes.buffer, '');
        scene = gltf.scene!;
        clips = gltf.animations;
      } else {
        scene = ObjectLoader().parse((jsonDecode(jsonEncode(scenes[spec['scene']])) as Map).cast<String, Object?>());
        clips = scene.animations.cast<AnimationClip>();
      }

      final after = (spec['after'] as Map?)?.cast<String, Object?>() ?? const {};

      for (final MapEntry(:key, :value) in ((after['pivot'] as Map?) ?? const {}).entries) {
        scene.getObjectByName(key as String)!.pivot = Vector3().fromArray((value as List).cast<num>());
      }

      texture(scene, after);

      AnimationClip clip(Object? name) => clips.firstWhere((c) => c.name == name);
      final options = (spec['options']! as Map).cast<String, Object?>();
      final animations = spec['animations'];

      if (animations == '*') {
        options['animations'] = clips;
      } else if (animations is List) {
        options['animations'] = [
          for (final a in animations)
            if (a is List) [for (final name in a) clip(name)] else clip(a),
        ];
      }

      final objects = spec['objects'] as List?;
      final input = objects == null ? scene : [for (final name in objects) scene.getObjectByName(name as String)!];

      final warnings = <String>[];
      setConsoleFunction((type, message, params) {
        if (type == 'warn' || type == 'error') {
          warnings.add(warning(message, params));
        }
      });

      final Object result;

      try {
        final exporter = GLTFExporter();

        if (spec['plugin'] == true) {
          exporter.register(_Marker.new);
        }

        result = await exporter.parseAsync(input, options);
      } finally {
        setConsoleFunction(null);
      }

      final expectedWarnings = [for (final w in spec['warnings']! as List) (w as String).replaceFirst(_prefix, '')];
      expect(warnings, expectedWarnings, reason: 'warnings');

      Map<String, Object?> json;
      Map<String, Object?> expected;

      if (spec['glb'] != null) {
        final glb = spec['glb']! as Map<String, Object?>;
        expect(result, isA<ByteBuffer>());
        final view = ByteData.view(result as ByteBuffer);
        final header = glb['header']! as List;
        expect(view.getUint32(0, Endian.little), header[0], reason: 'magic');
        expect(view.getUint32(4, Endian.little), header[1], reason: 'version');
        expect(view.getUint32(8, Endian.little), view.lengthInBytes, reason: 'total length');

        final jsonLength = view.getUint32(12, Endian.little);
        expect(jsonLength % 4, 0, reason: 'JSON chunk padding');
        expect(view.getUint32(16, Endian.little), (glb['jsonChunk']! as List)[1], reason: 'JSON chunk type');
        json = jsonDecode(utf8.decode(result.asUint8List(20, jsonLength))) as Map<String, Object?>;

        final binary = 20 + jsonLength;
        final chunk = glb['binChunk']! as List;
        expect(view.getUint32(binary, Endian.little), chunk[0], reason: 'binary chunk length');
        expect(view.getUint32(binary + 4, Endian.little), chunk[1], reason: 'binary chunk type');
        expect(
          base64.encode(result.asUint8List(binary + 8, view.getUint32(binary, Endian.little))),
          glb['bin'],
          reason: 'binary chunk',
        );
        expected = glb['json']! as Map<String, Object?>;
      } else {
        json = result as Map<String, Object?>;
        expected = spec['json']! as Map<String, Object?>;
      }

      final asset = expected['asset']! as Map<String, Object?>;
      expect((asset['generator']! as String).replaceFirst(_prefix, ''), 'GLTFExporter r$REVISION');
      same(json, {
        ...expected,
        'asset': {...asset, 'generator': 'ENT.GLTFExporter r$REVISION'},
      }, 'json');
    });
  }
}
