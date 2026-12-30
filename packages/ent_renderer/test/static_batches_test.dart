// Static batching without a GPU: which static meshes are joined, into how many meshes, when a square is joined again,
// and that a render list draws the joined meshes instead of those they cover. ent_flutter's static_test.dart draws
// them and compares the frames.

import 'package:ent/ent.dart';
import 'package:ent_renderer/ent_renderer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final red = MeshLambertMaterial({'color': 0xcc4422});
  final green = MeshLambertMaterial({'color': 0x44aa33});

  // 20 static boxes in two materials, within one square of the map.
  (Scene, List<Mesh>) field() {
    final boxes = [
      for (var i = 0; i < 5; i++)
        for (var j = 0; j < 4; j++)
          Mesh(BoxGeometry(0.8, 0.5 + (i + j) % 3 * 0.4, 0.8), (i + j).isEven ? red : green)
            ..position.set(i * 1.8 + 16.4, 0.4, j * 1.8 + 17.3)
            ..static = true,
    ];
    final scene = Scene();
    for (final box in boxes) {
      scene.add(box);
    }

    scene.updateMatrixWorld();
    return (scene, boxes);
  }

  test('static meshes that share a material join into one mesh, holding all their triangles', () {
    final (scene, boxes) = field();
    final statics = StaticBatches()..update(scene);
    expect(statics.meshes, hasLength(2));
    expect(boxes.every(statics.covers), isTrue);
    expect(statics.meshes.map((mesh) => mesh.material).toSet(), {red, green});
    final triangles = statics.meshes.fold(0, (sum, mesh) => sum + mesh.geometry.index!.count ~/ 3);
    expect(triangles, boxes.length * 12);
  });

  test('a joined mesh stands where its parts stood', () {
    final (scene, boxes) = field();
    final statics = StaticBatches()..update(scene);
    final joined = Box3();
    for (final mesh in statics.meshes) {
      joined.union(mesh.geometry.boundingBox!);
    }

    final placed = Box3();
    for (final box in boxes) {
      placed.union(Box3().setFromObject(box));
    }

    expect(joined.min.distanceTo(placed.min), lessThan(1e-4));
    expect(joined.max.distanceTo(placed.max), lessThan(1e-4));
  });

  test('a square is joined again only when what it holds changes', () {
    final (scene, boxes) = field();
    final statics = StaticBatches()..update(scene);
    expect(statics.joins, 2);
    statics.update(scene);
    expect(statics.joins, 2);

    boxes[0]
      ..visible = false
      ..refresh();
    statics.update(scene);
    expect(statics.joins, 3);
    expect(statics.covers(boxes[0]), isFalse);

    boxes[1]
      ..position.x += 0.5
      ..refresh();
    scene.updateMatrixWorld();
    statics.update(scene);
    expect(statics.joins, 4);

    boxes[2]
      ..material = boxes[2].material == red ? green : red
      ..refresh();
    statics.update(scene);
    expect(statics.joins, 6);

    boxes[3].refresh();
    scene.remove(boxes[3]);
    statics.update(scene);
    expect(statics.joins, 7);
    expect(statics.covers(boxes[3]), isFalse);

    boxes[4].refresh();
    statics.update(scene);
    expect(statics.joins, 7);
  });

  final camera = PerspectiveCamera(50, 1, 0.1, 100)
    ..position.set(20, 9, 31)
    ..lookAt(Vector3(20, 0, 20))
    ..updateMatrixWorld();

  // A field of 20 boxes under one static group, two of them under a static group of their own.
  (Scene, Group, List<Mesh>) branch() {
    final (_, boxes) = field();
    final top = Group()..static = true;
    final inner = Group()..static = true;
    for (final box in boxes) {
      box.static = false;
    }

    for (final box in boxes.skip(2)) {
      top.add(box);
    }

    inner
      ..add(boxes[0])
      ..add(boxes[1]);
    top.add(inner);
    final scene = Scene()..add(top);
    scene.updateMatrixWorld();
    return (scene, top, boxes);
  }

  test('a change in a static branch is joined only after refresh, from however deep', () {
    final (scene, top, boxes) = branch();
    final statics = StaticBatches()..update(scene);
    expect(statics.joins, 2);
    expect(boxes.every(statics.covers), isTrue);

    boxes[0].material = boxes[0].material == red ? green : red;
    boxes[5].visible = false;
    top.add(Mesh(BoxGeometry(1, 1, 1), red)..position.set(17, 0, 17));
    statics.update(scene);
    expect(statics.joins, 2);
    expect(statics.covers(boxes[5]), isTrue);

    boxes[0].refresh();
    scene.updateMatrixWorld();
    statics.update(scene);
    expect(statics.joins, 4);
    expect(statics.covers(boxes[5]), isFalse);
    expect(statics.covers(top.children.last), isTrue);
    expect(statics.meshes.fold(0, (sum, mesh) => sum + mesh.geometry.index!.count ~/ 3), 20 * 12);
  });

  test('hiding or removing the top of a static branch shows at once, and its squares are joined without it', () {
    final (scene, top, boxes) = branch();
    final statics = StaticBatches()..update(scene);
    top.visible = false;
    statics.update(scene);
    expect(statics.meshes, isEmpty);
    expect(boxes.any(statics.covers), isFalse);

    top.visible = true;
    statics.update(scene);
    expect(statics.meshes, hasLength(2));
    expect(boxes.every(statics.covers), isTrue);

    scene.remove(top);
    statics.update(scene);
    expect(statics.meshes, isEmpty);
    expect(boxes.any(statics.covers), isFalse);
  });

  test('a static branch whose pieces are all joined is left out of walks until refresh', () {
    final (scene, top, _) = branch();
    final statics = StaticBatches();
    final list = RenderList()..build(scene, camera, statics: statics);
    expect(statics.skips(top), isTrue);
    expect(list.opaque.map((item) => item.object).toSet(), statics.meshes.toSet());

    top.add(PointLight(0xffffff));
    list.build(scene, camera, statics: statics);
    expect(list.lights, isEmpty);

    top.refresh();
    list.build(scene, camera, statics: statics);
    expect(list.lights, hasLength(1));
    expect(statics.skips(top), isFalse);
  });

  test('a static branch with a mesh drawn as it is gets walked, drawing it beside the joined meshes', () {
    final (scene, top, _) = branch();
    final both = Mesh(
      BoxGeometry(1, 1, 1)
        ..addGroup(0, 18, 0)
        ..addGroup(18, 18, 1),
      [red, green],
    )..position.set(18, 0, 18);
    top
      ..add(both)
      ..refresh();
    scene.updateMatrixWorld();
    final statics = StaticBatches();
    final list = RenderList()..build(scene, camera, statics: statics);
    expect(statics.skips(top), isFalse);
    expect(statics.meshes, hasLength(2));
    expect(list.opaque.map((item) => item.object).toSet(), {...statics.meshes, both});
  });

  test('squares of the map split the joined meshes; unmarked and multi-material meshes are drawn as they are', () {
    final (scene, boxes) = field();
    final statics = StaticBatches()..cell = 4;
    statics.update(scene);
    expect(statics.meshes.length, greaterThan(2));

    final loose = Mesh(BoxGeometry(1, 1, 1), red);
    final both = Mesh(
      BoxGeometry(1, 1, 1)
        ..addGroup(0, 18, 0)
        ..addGroup(18, 18, 1),
      [red, green],
    )..static = true;
    final glass = Mesh(BoxGeometry(1, 1, 1), MeshLambertMaterial({'transparent': true, 'opacity': 0.5}))
      ..position.set(18, 0, 18)
      ..static = true;
    scene
      ..add(loose)
      ..add(both)
      ..add(glass)
      ..updateMatrixWorld();
    statics.update(scene);
    expect(statics.covers(loose), isFalse);
    expect(statics.covers(both), isFalse);
    expect(statics.covers(glass), isTrue);
  });

  test('a render list draws the joined meshes instead of those they cover', () {
    final (scene, boxes) = field();
    final camera = PerspectiveCamera(50, 1, 0.1, 100)
      ..position.set(20, 9, 31)
      ..lookAt(Vector3(20, 0, 20))
      ..updateMatrixWorld();
    final statics = StaticBatches()..update(scene);
    final list = RenderList()..build(scene, camera, statics: statics);
    expect(list.opaque, hasLength(2));
    expect(list.opaque.map((item) => item.object).toSet(), statics.meshes.toSet());

    list.build(scene, camera);
    expect(list.opaque, hasLength(boxes.length));
  });

  test('drawing another scene in between, as post-processing does, joins nothing again', () {
    final (scene, boxes) = field();
    final camera = PerspectiveCamera(50, 1, 0.1, 100)
      ..position.set(20, 9, 31)
      ..lookAt(Vector3(20, 0, 20))
      ..updateMatrixWorld();

    // A pass's own scene: a quad, nothing static.
    final pass = Scene()..add(Mesh(PlaneGeometry(2, 2), MeshBasicMaterial())..position.set(20, 2, 24));
    pass.updateMatrixWorld();
    final statics = StaticBatches();
    final list = RenderList();
    for (var frame = 0; frame < 3; frame++) {
      list.build(scene, camera, statics: statics);
      expect(list.opaque, hasLength(2), reason: 'frame $frame, the scene');
      list.build(pass, camera, statics: statics);
      expect(list.opaque, hasLength(1), reason: 'frame $frame, the pass');
    }

    expect(statics.joins, 2);
    list.build(scene, camera, statics: statics);
    expect(boxes.every(statics.covers), isTrue);
  });
}
