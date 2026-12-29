// Static batching, rendered offscreen by Impeller under `flutter test --enable-impeller --enable-flutter-gpu`: meshes
// marked static that share a material draw as one joined mesh, the frame looking as it does without the mark, and a
// square of the map is joined again when what it holds changes.
@Timeout(Duration(minutes: 2))
library;

import 'dart:ui' as ui;

import 'package:ent_flutter/ent_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

// The frame [renderer] draws of [scene], as RGBA bytes.
Future<List<int>> frame(FlutterGpuRenderer renderer, Object3D scene, Camera camera) async {
  renderer.render(scene, camera);
  final image = renderer.texture!.asImage();
  await renderer.idle();
  return (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List();
}

// How many pixels of [a] and [b] differ by more than 2 in any channel.
int differ(List<int> a, List<int> b) {
  var count = 0;
  for (var i = 0; i < a.length; i += 4) {
    for (var c = 0; c < 3; c++) {
      if ((a[i + c] - b[i + c]).abs() > 2) {
        count++;
        break;
      }
    }
  }

  return count;
}

void main() {
  late FlutterGpuRenderer renderer;

  setUp(() async {
    renderer = await FlutterGpuRenderer.create()
      ..setSize(96, 96)
      ..setClearColor(0x336699);
  });

  tearDown(() => renderer.dispose());

  // The field stands off the origin, inside one square of the map, as squares break at zero.
  final camera = PerspectiveCamera(50, 1, 0.1, 100)
    ..position.set(20, 9, 31)
    ..lookAt(Vector3(20, 0, 20));

  // A field of boxes of two materials round a lit plane, the boxes casting shadows onto it, all marked static.
  final red = MeshLambertMaterial({'color': 0xcc4422});
  final green = MeshLambertMaterial({'color': 0x44aa33});
  List<Mesh> boxes() => [
    for (var i = 0; i < 5; i++)
      for (var j = 0; j < 4; j++)
        Mesh(BoxGeometry(0.8, 0.5 + (i + j) % 3 * 0.4, 0.8), (i + j).isEven ? red : green)
          ..position.set(i * 1.8 + 16.4, 0.4, j * 1.8 + 17.3)
          ..rotation.y = i * 0.3
          ..castShadow = true
          ..static = true,
  ];

  Scene field(List<Mesh> boxes) {
    final sun = DirectionalLight(0xffffff, 2)
      ..position.set(24, 8, 23)
      ..castShadow = true;
    sun.target.position.set(20, 0, 20);
    (sun.shadow.camera as OrthographicCamera)
      ..left = -8
      ..right = 8
      ..top = 8
      ..bottom = -8;
    final scene = Scene()
      ..add(AmbientLight(0xffffff, 0.4))
      ..add(sun)
      ..add(sun.target)
      ..add(
        Mesh(PlaneGeometry(14, 14)..rotateX(-1.5707963), MeshLambertMaterial({'color': 0xdddddd}))
          ..position.set(20, 0, 20)
          ..receiveShadow = true,
      );
    for (final box in boxes) {
      scene.add(box);
    }

    return scene;
  }

  test('static meshes that share a material draw as one, and the frame looks as it does without the mark', () async {
    renderer.shadowMap.enabled = true;
    final unmarked = boxes();
    for (final box in unmarked) {
      box.static = false;
    }

    final want = await frame(renderer, field(unmarked), camera);
    final alone = renderer.info.render.calls;

    // The boxes and their shadows show: the frame is far from the bare plane's.
    expect(differ(want, await frame(renderer, field([]), camera)), greaterThan(want.length ~/ 4 ~/ 10));
    final got = await frame(renderer, field(boxes()), camera);
    final joined = renderer.info.render.calls;

    // 20 boxes in two materials, drawn twice (the shadow pass and the frame): 40 draws become 4, and the plane's 1.
    expect(alone, 41);
    expect(joined, 5);
    expect(differ(got, want), lessThan(want.length ~/ 4 ~/ 200), reason: 'pixels differing beyond 2/255');
    expect(renderer.statics.joins, 2);
  });

  test('a square is joined again only when what it holds changes', () async {
    final placed = boxes();
    final scene = field(placed);
    await frame(renderer, scene, camera);
    expect(renderer.statics.joins, 2);

    // Nothing changed: nothing joined again.
    await frame(renderer, scene, camera);
    expect(renderer.statics.joins, 2);

    // A box hidden, one moved, one given the other material, one removed, each followed by refresh as a static
    // object's changes must be: each joins its material's mesh again, and the frame looks as it does drawn without
    // the mark.
    placed[0]
      ..visible = false
      ..refresh();
    await frame(renderer, scene, camera);
    expect(renderer.statics.joins, 3);
    placed[1]
      ..position.x += 0.5
      ..refresh();
    await frame(renderer, scene, camera);
    expect(renderer.statics.joins, 4);
    placed[2]
      ..material = placed[2].material == red ? green : red
      ..refresh();
    await frame(renderer, scene, camera);
    expect(renderer.statics.joins, 6);
    placed[3].refresh();
    scene.remove(placed[3]);
    final got = await frame(renderer, scene, camera);
    expect(renderer.statics.joins, 7);

    for (final box in placed) {
      box.static = false;
    }

    final want = await frame(renderer, scene, camera);
    expect(differ(got, want), lessThan(want.length ~/ 4 ~/ 200));
  });

  test('boxes far apart join in squares of their own, so each square is culled on its own', () async {
    renderer.statics.cell = 4;
    await frame(renderer, field(boxes()), camera);

    // The boxes span 16.4 to 23.6 by 17.3 to 22.7 metres: in squares of 4, columns 4 to 5 and rows 4 to 5, so up to
    // four squares, in two materials.
    expect(renderer.statics.meshes.length, greaterThan(2));
    expect(renderer.statics.meshes.length, lessThanOrEqualTo(8));
  });

  test('multi-material meshes are drawn as they are, though marked, and transparent ones are joined', () async {
    final glass = Mesh(
      BoxGeometry(1, 1, 1),
      MeshLambertMaterial({'color': 0xffffff, 'transparent': true, 'opacity': 0.5}),
    )..static = true;
    final both =
        Mesh(
            BoxGeometry(1, 1, 1)
              ..addGroup(0, 18, 0)
              ..addGroup(18, 18, 1),
            [red, green],
          )
          ..position.x = 2
          ..static = true;
    final scene = Scene()
      ..add(AmbientLight(0xffffff, 1))
      ..add(glass)
      ..add(both);
    await frame(renderer, scene, camera);
    expect(renderer.statics.covers(glass), isTrue);
    expect(renderer.statics.covers(both), isFalse);
    expect(renderer.statics.meshes, hasLength(1));
  });
}
