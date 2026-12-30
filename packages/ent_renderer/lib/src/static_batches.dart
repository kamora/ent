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
///
/// A static branch is gathered at its first render and again only after [Object3D.refresh]; its squares are joined
/// again when that finds them changed. Until then a change inside the branch may or may not show. A branch whose
/// shown pieces are all joined is not walked at all: its joined meshes stand for it. Hiding, removing or adding the
/// top of a branch shows at once, as the walk meets it or not.
///
/// Each scene a renderer draws keeps its own branches and joined meshes, so drawing another scene in between, such as
/// a post-processing pass's quad, a minimap's or a heads-up display's, forgets nothing and joins nothing again.
class StaticBatches {
  /// How wide each square of the map is, in metres.
  double cell = 64;

  /// The meshes drawn instead of the static ones.
  Iterable<Mesh> get meshes => _batches.values.map((batch) => batch.mesh);

  /// How many times a square has been joined since the renderer was made.
  int get joins => _joins;

  int _joins = 0;

  // What each static mesh was like when its key was last worked out.
  final Expando<_Seen> _seen = Expando();

  // What each scene's walks gathered and joined, and the scene the last [begin] named.
  final Expando<_Scene> _scenes = Expando();
  _Scene _now = _Scene();

  Map<_Key, _Batch> get _batches => _now.batches;
  Expando<_Branch> get _branches => _now.branches;
  Set<_Branch> get _met => _now.met;
  Set<_Branch> get _live => _now.live;
  Map<_Key, Set<_Branch>> get _holders => _now.holders;
  Set<_Key> get _touched => _now.touched;
  Set<_Key> get _changed => _now.changed;
  Set<Object3D> get _covered => _now.covered;
  _Branch? get _entered => _now.entered;
  set _entered(_Branch? branch) => _now.entered = branch;

  /// Whether [object] is drawn as part of a joined mesh rather than on its own, as of the last [finish].
  bool covers(Object3D object) => _covered.contains(object);

  /// Whether the static branch [enter] took last joins [object], which a walk inside it then leaves to the joined mesh.
  bool takes(Object3D object) => _entered?.joined.contains(object) ?? false;

  /// Whether a walk over the scene after the last one can leave out [object] and everything under it: it is the top of
  /// a static branch that walk met, whose shown pieces are all joined.
  bool skips(Object3D object) {
    final branch = _branches[object];
    if (branch == null) {
      return false;
    }

    if (!branch.whole) {
      return false;
    }

    return _live.contains(branch);
  }

  /// Finds [scene]'s static branches (its matrices up to date) and joins the squares that changed. A render list that
  /// walks the scene anyway does the same with [begin], [enter] for each top of a static branch it meets, and
  /// [finish].
  void update(Object3D scene) {
    begin(scene);
    _walk(scene);
    finish();
  }

  void _walk(Object3D object) {
    if (!object.visible) {
      return;
    }

    if (object.static) {
      enter(object);
      return;
    }

    for (final child in object.children) {
      _walk(child);
    }
  }

  /// Starts a walk's gathering of static branches, over [scene]: each scene keeps its own; without one, the scene of the
  /// last walk.
  void begin([Object3D? scene]) {
    if (scene != null) {
      _now = _scenes[scene] ??= _Scene();
    }

    _met.clear();
    _entered = null;
  }

  /// Takes [top], the top of a static branch met on a walk over the scene that skips what is hidden; gathers the branch
  /// again when [Object3D.refreshes] changed since it was last gathered. Returns whether the walk can leave the branch
  /// out, as its joined meshes stand for all it shows; otherwise the walk goes on into it, leaving the meshes this
  /// [covers] to the joined ones.
  bool enter(Object3D top) {
    var branch = _branches[top];
    if (branch != null) {
      if (branch.refreshes != top.refreshes) {
        if (_live.remove(branch)) {
          _drop(branch);
        }

        branch = null;
      } else if (!_live.contains(branch)) {
        // The last walk did not meet it, so it was forgotten.
        branch = null;
      }
    }

    branch ??= _branches[top] = _gather(top);
    _met.add(branch);
    _entered = branch;
    return branch.whole;
  }

  /// Ends the gathering: forgets the branches the walk did not meet and joins the squares that changed.
  void finish() {
    for (final branch in _live) {
      if (!_met.contains(branch)) {
        _drop(branch);
      }
    }

    _live
      ..clear()
      ..addAll(_met);

    final rebuilt = <_Key, List<Mesh>>{};
    for (final key in _touched) {
      final members = [for (final branch in _holders[key] ?? const <_Branch>{}) ...branch.meshes[key]!];
      final batch = _batches[key];
      if (batch != null) {
        if (!_changed.contains(key)) {
          if (_same(batch.members, members)) {
            continue;
          }
        }

        _batches.remove(key);
        _covered.removeAll(batch.members);
        batch.mesh.geometry.dispose();
      }

      rebuilt[key] = members;
    }

    for (final MapEntry(key: key, value: members) in rebuilt.entries) {
      if (members.isEmpty) {
        continue;
      }

      _covered.addAll(members);
      _batches[key] = _Batch(members, _join(key, members));
      _joins++;
    }

    _touched.clear();
    _changed.clear();
  }

  // Gathers the joinable meshes [top]'s branch shows, by the key each is joined under.
  _Branch _gather(Object3D top) {
    final branch = _Branch(top.refreshes);
    void walk(Object3D object) {
      if (!object.visible) {
        return;
      }

      if (_joinable(object)) {
        final mesh = object as Mesh;
        branch.meshes.putIfAbsent(_keyFor(mesh), () => []).add(mesh);
        branch.joined.add(mesh);
      } else if (_drawn(object)) {
        branch.whole = false;
      }

      for (final child in object.children) {
        walk(child);
      }
    }

    walk(top);
    for (final key in branch.meshes.keys) {
      _holders.putIfAbsent(key, () => {}).add(branch);
      _touched.add(key);
    }

    return branch;
  }

  // Forgets what [branch] held: its squares are joined again without it.
  void _drop(_Branch branch) {
    for (final key in branch.meshes.keys) {
      final holders = _holders[key]!..remove(branch);
      if (holders.isEmpty) {
        _holders.remove(key);
      }

      _touched.add(key);
    }
  }

  // The key [mesh] is joined under: the one it had while it is as it was, else a new one, and both squares change.
  _Key _keyFor(Mesh mesh) {
    final seen = _seen[mesh];
    if (seen != null) {
      if (seen.matches(mesh)) {
        return seen.key;
      }

      _changed.add(seen.key);
      _touched.add(seen.key);
    }

    final key = _keyOf(mesh);
    _changed.add(key);
    _seen[mesh] = _Seen(mesh, key);
    return key;
  }

  // Whether a render list or a shadow pass draws [object] itself, or does something with it, such as a light or a
  // level of detail.
  static bool _drawn(Object3D object) {
    if (object is Mesh) {
      return true;
    }

    if (object is Line) {
      return true;
    }

    if (object is Points) {
      return true;
    }

    if (object is Sprite) {
      return true;
    }

    if (object is Light) {
      return true;
    }

    return object is LOD;
  }

  // Whether [a] and [b] hold the very same meshes, in any order.
  static bool _same(List<Mesh> a, List<Mesh> b) {
    if (a.length != b.length) {
      return false;
    }

    return a.toSet().containsAll(b);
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

// What the walks over one scene gathered and joined.
class _Scene {
  final Map<_Key, _Batch> batches = {};

  // What each static branch was gathered into, by its top.
  final Expando<_Branch> branches = Expando();

  // The branches met by this walk, and by the last one.
  final Set<_Branch> met = {};
  final Set<_Branch> live = {};

  // The branches that hold meshes under each key.
  final Map<_Key, Set<_Branch>> holders = {};

  // The keys whose meshes may differ from those joined, and those where a mesh itself changed.
  final Set<_Key> touched = {};
  final Set<_Key> changed = {};

  final Set<Object3D> covered = {};

  // The branch [StaticBatches.enter] took last.
  _Branch? entered;
}

// A static branch as it was gathered: its joinable meshes by key, while its top's refreshes stay [refreshes].
class _Branch {
  _Branch(this.refreshes);

  final int refreshes;
  final Map<_Key, List<Mesh>> meshes = {};
  final Set<Mesh> joined = {};

  // Whether every piece it shows is joined, so a walk can leave it out.
  bool whole = true;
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
