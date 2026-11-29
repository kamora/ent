// A rocket thrown at a spot: it flies an arc under gravity, solved to come down there, and stops at the first voxel
// its path enters, which may be short of the spot when a hill is in the way.

import 'dart:math' as math;

import 'package:ent_flutter/ent_flutter.dart';

/// A rocket in a [VoxelWorld], in the world's own coordinates, as a child of the world.
class Rocket extends Object3D {
  /// A rocket leaving [from] to come down on [to], both in the world's coordinates.
  Rocket(this.world, Vector3 from, Vector3 to) {
    final distance = from.distanceTo(to);

    // Longer throws take longer, within reason.
    final time = (0.4 + distance / 32).clamp(0.4, 1.6).toDouble();

    velocity
      ..copy(to)
      ..sub(from)
      ..divideScalar(time);
    velocity.y += 0.5 * gravity * time;
    position.copy(from);

    final metal = MeshStandardMaterial({'color': 0xb8bcc4, 'metalness': 0.6, 'roughness': 0.4});
    final paint = MeshStandardMaterial({'color': 0xd8402c, 'roughness': 0.6});

    // Pointing along +z, which the flight turns along its velocity.
    add(Mesh(BoxGeometry(0.22, 0.22, 0.6), metal));
    add(Mesh(BoxGeometry(0.16, 0.16, 0.18), paint)..position.z = 0.38);
    add(Mesh(BoxGeometry(0.5, 0.06, 0.16), paint)..position.z = -0.26);
    add(Mesh(BoxGeometry(0.06, 0.5, 0.16), paint)..position.z = -0.26);
    _turn();
  }

  /// How fast it falls, in voxels per second squared.
  static const gravity = 30.0;

  final VoxelWorld world;

  /// Its velocity, in voxels per second.
  final Vector3 velocity = Vector3();

  /// Whether it has fallen out of the world without hitting anything.
  bool lost = false;

  /// Flies on by [delta] seconds and returns the centre of the voxel it ran into, in the world's coordinates, or `null`
  /// while it flies on. The world's matrix must be current.
  Vector3? fly(double delta) {
    velocity.y -= gravity * delta;

    final step = velocity.clone().multiplyScalar(delta);
    final length = step.length();
    final hit = world.pick(Ray(world.localToWorld(position.clone()), step.clone().normalize()), far: length);

    if (hit != null) {
      return Vector3(hit.x + 0.5, hit.y + 0.5, hit.z + 0.5);
    }

    position.add(step);
    lost = position.y < -10;
    _turn();
    return null;
  }

  void _turn() {
    quaternion.setFromUnitVectors(Vector3(0, 0, 1), velocity.clone().normalize());
  }
}

/// Where a throw at the voxel ([x], [y], [z]) aims: the middle of the face it was picked on, along
/// [normal].
Vector3 aim(int x, int y, int z, Vector3 normal) {
  return Vector3(x + 0.5 + normal.x * 0.5, y + 0.5 + normal.y * 0.5, z + 0.5 + normal.z * 0.5);
}

/// The angle about y that faces from [from] to [to].
double facing(Vector3 from, Vector3 to) => math.atan2(to.x - from.x, to.z - from.z);
