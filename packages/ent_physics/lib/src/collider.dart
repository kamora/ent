part of '../ent_physics.dart';

/// Something static that bodies touch: its triangles in world space, moved as a whole by [position]. A [trigger]
/// reports bodies entering it and does not push them.
abstract class Collider {
  Collider._(this.triangles, this.material, this.trigger, this.userData) {
    for (var i = 0; i < triangles.length; i += 3) {
      _min.min(_vector3(triangles, i));
      _max.max(_vector3(triangles, i));
    }
  }

  /// Three coordinates per vertex, three vertices per triangle, counter-clockwise as seen from the front: a triangle
  /// touches only what is in front of it.
  final Float64List triangles;

  final PhysicsMaterial material;

  final bool trigger;

  /// What the app hangs on it, to know it again in a contact.
  Object? userData;

  /// Added to every vertex: moves the collider without rebuilding its triangles.
  final Vector3 position = Vector3();

  final Vector3 _min = Vector3(double.infinity, double.infinity, double.infinity);

  final Vector3 _max = Vector3(double.negativeInfinity, double.negativeInfinity, double.negativeInfinity);
}

/// A triangle mesh.
class MeshCollider extends Collider {
  /// A collider of [triangles], laid out as [Collider.triangles].
  MeshCollider(
    Float64List triangles, {
    PhysicsMaterial material = PhysicsMaterial.standard,
    bool trigger = false,
    Object? userData,
  }) : super._(triangles, material, trigger, userData);

  /// The triangles of [mesh]'s geometry where the mesh is now: through its world matrix, which this updates first,
  /// also from a [Object3D.matrix] set by hand. A trigger made from it needs a closed mesh, to tell inside from
  /// outside.
  factory MeshCollider.fromMesh(
    Mesh mesh, {
    PhysicsMaterial material = PhysicsMaterial.standard,
    bool trigger = false,
    Object? userData,
  }) {
    mesh.updateWorldMatrix(true, false, true);
    final geometry = mesh.geometry;
    final positions = geometry.getAttribute('position');
    if (positions == null) {
      throw ArgumentError.value(mesh, 'mesh', 'has no position attribute');
    }

    final index = geometry.index;
    final count = index?.count ?? positions.count;
    final triangles = Float64List(count ~/ 3 * 9);
    final vertex = Vector3();
    for (var i = 0; i < count ~/ 3 * 3; i++) {
      final v = index == null ? i : index.getX(i).toInt();
      vertex
        ..set(positions.getX(v), positions.getComponent(v, 1), positions.getComponent(v, 2))
        ..applyMatrix4(mesh.matrixWorld);
      triangles
        ..[i * 3] = vertex.x
        ..[i * 3 + 1] = vertex.y
        ..[i * 3 + 2] = vertex.z;
    }

    return MeshCollider(triangles, material: material, trigger: trigger, userData: userData);
  }
}

/// A box centred on [Collider.position], [size] along each axis.
class BoxCollider extends Collider {
  BoxCollider(
    Vector3 size, {
    PhysicsMaterial material = PhysicsMaterial.standard,
    bool trigger = false,
    Object? userData,
  }) : super._(_box(size), material, trigger, userData);

  static Float64List _box(Vector3 size) {
    final corners = [
      for (var i = 0; i < 8; i++)
        [
          i & 1 == 0 ? -size.x / 2 : size.x / 2,
          i & 2 == 0 ? -size.y / 2 : size.y / 2,
          i & 4 == 0 ? -size.z / 2 : size.z / 2,
        ],
    ];

    // Each face as two counter-clockwise triangles, seen from outside.
    const faces = [
      [0, 2, 3, 1],
      [4, 5, 7, 6],
      [0, 1, 5, 4],
      [2, 6, 7, 3],
      [0, 4, 6, 2],
      [1, 3, 7, 5],
    ];
    return Float64List.fromList([
      for (final f in faces)
        for (final c in [f[0], f[1], f[2], f[0], f[2], f[3]]) ...corners[c],
    ]);
  }
}

Vector3 _vector3(Float64List list, int i) => Vector3(list[i], list[i + 1], list[i + 2]);
