// Static batching, as Unity does it: meshes marked `static` that share a material are joined into one mesh for each
// square of the map, and drawn as it, in a handful of draws rather than one each. Backend-independent, like the render
// list it feeds.

import 'dart:typed_data';

import 'package:ent/ent.dart';

/// The meshes a renderer joins because they are marked [Object3D.static]: within each square of [cell] metres (on the
/// ground plane, x and z), those that share the very same material object, cast and receive shadows alike, are on the
/// same layers and render order, and whose geometries have the same attributes, are joined into one mesh in world
/// space, which the renderer draws instead of them. The scene graph keeps the meshes themselves, for raycasting and the
/// app's own code.
///
/// Joined are plain [Mesh]es with one material that is not transmissive, whose geometry has no morph targets and whose
/// every ancestor is visible. Skinned, instanced and batched meshes are drawn as they are. Transparent meshes are
/// joined too, as Unity joins them: a joined mesh is sorted among the others as a whole, so its own parts keep the
/// order they were joined in, which suits panes that do not overlap, such as windows.
/// A square is joined again when what it holds changes: a static mesh added, removed, hidden, moved, or given another
/// material or geometry. Static meshes are not meant to change, as joining costs far more than a draw.
class StaticBatches {
  /// How wide each square of the map is, in metres.
  double cell = 64;

  /// The meshes drawn instead of the static ones.
  Iterable<Mesh> get meshes => _batches.values.map((batch) => batch.mesh);

  /// How many times a square has been joined since the renderer was made.
  int get joins => _joins;

  final Map<_Key, _Batch> _batches = {};

  // What each static mesh was like when its key was last worked out.
  final Expando<_Seen> _seen = Expando();
  final Set<Object3D> _covered = {};
  int _joins = 0;

  /// Whether [object] is drawn as part of a joined mesh rather than on its own.
  bool covers(Object3D object) => _covered.contains(object);

  /// Finds [scene]'s static meshes (its matrices up to date) and joins the squares whose meshes changed. Each mesh
  /// keeps the key it was last joined under while its material, geometry, settings and place stay the same, so a
  /// frame where nothing changed costs a walk over the scene and a few comparisons for each static mesh. A render
  /// list that walks the scene anyway does the same with [begin], [take] for each object it meets, and [finish].
  void update(Object3D scene) {
    begin();
    _walk(scene);
    finish();
  }

  void _walk(Object3D object) {
    if (!object.visible) {
      return;
    }

    take(object);
    for (final child in object.children) {
      _walk(child);
    }
  }

  /// Starts a frame's gathering of static meshes.
  void begin() {
    _found.clear();
    _changed.clear();
  }

  /// Takes [object], met on a walk over the scene that skips what is hidden, when it is a static mesh this joins;
  /// returns whether it did, and the walk then leaves it to the joined mesh.
  bool take(Object3D object) {
    if (!object.static) {
      return false;
    }

    if (!_joinable(object)) {
      return false;
    }

    final mesh = object as Mesh;
    final seen = _seen[mesh];
    if (seen != null) {
      if (seen.matches(mesh)) {
        _found.putIfAbsent(seen.key, () => []).add(mesh);
        return true;
      }
    }

    final key = _keyOf(mesh);
    if (seen != null) {
      _changed.add(seen.key);
    }

    _changed.add(key);
    _seen[mesh] = _Seen(mesh, key);
    _found.putIfAbsent(key, () => []).add(mesh);
    return true;
  }

  /// Ends the gathering: joins the squares whose meshes changed and drops those left empty.
  void finish() {
    for (final key in _batches.keys.where((key) => !_found.containsKey(key)).toList()) {
      _batches.remove(key)!.mesh.geometry.dispose();
    }

    _covered.clear();
    for (final MapEntry(key: key, value: members) in _found.entries) {
      _covered.addAll(members);
      final batch = _batches[key];
      if (batch != null) {
        if (!_changed.contains(key)) {
          if (_same(batch.members, members)) {
            continue;
          }
        }

        batch.mesh.geometry.dispose();
      }

      _batches[key] = _Batch(members, _join(key, members));
      _joins++;
    }
  }

  // The static meshes gathered this frame, by what they are joined with, and the keys of those that changed since the
  // last frame, with the keys they had before.
  final Map<_Key, List<Mesh>> _found = {};
  final Set<_Key> _changed = {};

  // Whether [a] and [b] hold the very same meshes in the same order.
  static bool _same(List<Mesh> a, List<Mesh> b) {
    if (a.length != b.length) {
      return false;
    }

    for (var i = 0; i < a.length; i++) {
      if (!identical(a[i], b[i])) {
        return false;
      }
    }

    return true;
  }

  bool _joinable(Object3D object) {
    if (object is! Mesh) {
      return false;
    }

    if (object is InstancedMesh) {
      return false;
    }

    if (object is SkinnedMesh) {
      return false;
    }

    if (object is BatchedMesh) {
      return false;
    }

    final material = object.material;
    if (material is! Material) {
      return false;
    }

    if (material is MeshPhysicalMaterial) {
      if (material.transmission > 0) {
        return false;
      }
    }

    return object.geometry.morphAttributes.isEmpty;
  }

  _Key _keyOf(Mesh mesh) {
    final geometry = mesh.geometry;
    final sphere = geometry.boundingSphere ?? (geometry..computeBoundingSphere()).boundingSphere!;
    final centre = sphere.center.clone()..applyMatrix4(mesh.matrixWorld);
    final attributes = [
      for (final MapEntry(key: name, value: attribute) in geometry.attributes.entries)
        '$name:${attribute.itemSize}:${attribute.normalized}',
    ]..sort();
    return _Key(
      (centre.x / cell).floor(),
      (centre.z / cell).floor(),
      mesh.material! as Material,
      mesh.castShadow,
      mesh.receiveShadow,
      mesh.layers.mask,
      mesh.renderOrder,
      attributes.join(' '),
    );
  }

  Mesh _join(_Key key, List<Mesh> members) {
    final placed = [for (final mesh in members) mesh.geometry.clone()..applyMatrix4(mesh.matrixWorld)];
    final geometry = BufferGeometry();
    for (final name in placed.first.attributes.keys) {
      final size = placed.first.getAttribute(name)!.itemSize;
      final data = Float32List(placed.fold(0, (sum, part) => sum + part.getAttribute(name)!.count) * size);
      var at = 0;
      for (final part in placed) {
        final attribute = part.getAttribute(name)!;
        for (var i = 0; i < attribute.count; i++) {
          for (var c = 0; c < size; c++) {
            data[at++] = attribute.getComponent(i, c).toDouble();
          }
        }
      }

      geometry.setAttribute(name, Float32BufferAttribute(data, size, placed.first.getAttribute(name)!.normalized));
    }

    final indices = <int>[];
    var offset = 0;
    for (final part in placed) {
      final count = part.getAttribute('position')!.count;
      final index = part.index;
      final range = part.drawRange;
      final first = range.start.toInt();
      final last = index == null ? count : index.count;
      final end = range.count == double.infinity ? last : (first + range.count.toInt()).clamp(first, last);
      for (var i = first; i < end; i++) {
        indices.add(offset + (index == null ? i : index.getX(i).toInt()));
      }

      offset += count;
      part.dispose();
    }

    geometry
      ..setIndex(
        offset > 65535
            ? Uint32BufferAttribute(Uint32List.fromList(indices), 1)
            : Uint16BufferAttribute(Uint16List.fromList(indices), 1),
      )
      ..computeBoundingSphere()
      ..computeBoundingBox();
    return Mesh(geometry, key.material)
      ..name = 'static batch'
      ..castShadow = key.castShadow
      ..receiveShadow = key.receiveShadow
      ..renderOrder = key.renderOrder
      ..layers.mask = key.layers
      ..matrixAutoUpdate = false
      ..matrixWorldAutoUpdate = false;
  }
}

class _Batch {
  _Batch(this.members, this.mesh);

  final List<Mesh> members;
  final Mesh mesh;
}

// A static mesh as it was when its key was worked out: while it still is, the key stands.
class _Seen {
  _Seen(Mesh mesh, this.key)
    : material = mesh.material,
      geometry = mesh.geometry,
      castShadow = mesh.castShadow,
      receiveShadow = mesh.receiveShadow,
      layers = mesh.layers.mask,
      renderOrder = mesh.renderOrder,
      matrix = Float64List.fromList(mesh.matrixWorld.elements.map((e) => e.toDouble()).toList());

  final _Key key;
  final Object? material;
  final BufferGeometry geometry;
  final bool castShadow;
  final bool receiveShadow;
  final int layers;
  final int renderOrder;
  final Float64List matrix;

  bool matches(Mesh mesh) {
    if (!identical(mesh.material, material)) {
      return false;
    }

    if (!identical(mesh.geometry, geometry)) {
      return false;
    }

    if (mesh.castShadow != castShadow) {
      return false;
    }

    if (mesh.receiveShadow != receiveShadow) {
      return false;
    }

    if (mesh.layers.mask != layers) {
      return false;
    }

    if (mesh.renderOrder != renderOrder) {
      return false;
    }

    final elements = mesh.matrixWorld.elements;
    for (var i = 0; i < 16; i++) {
      if (elements[i] != matrix[i]) {
        return false;
      }
    }

    return true;
  }
}

class _Key {
  _Key(
    this.x,
    this.z,
    this.material,
    this.castShadow,
    this.receiveShadow,
    this.layers,
    this.renderOrder,
    this.attributes,
  );

  final int x;
  final int z;
  final Material material;
  final bool castShadow;
  final bool receiveShadow;
  final int layers;
  final int renderOrder;
  final String attributes;

  @override
  bool operator ==(Object other) =>
      other is _Key &&
      other.x == x &&
      other.z == z &&
      identical(other.material, material) &&
      other.castShadow == castShadow &&
      other.receiveShadow == receiveShadow &&
      other.layers == layers &&
      other.renderOrder == renderOrder &&
      other.attributes == attributes;

  @override
  int get hashCode =>
      Object.hash(x, z, identityHashCode(material), castShadow, receiveShadow, layers, renderOrder, attributes);
}
