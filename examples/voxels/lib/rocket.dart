// A guided rocket: it leaves the launcher in a straight line along the barrel, then turns toward its target, harder
// the longer it flies, so it comes round to it; once it has it ahead, should it pass it without hitting anything it
// flies on straight. It stops at the first voxel its path enters, which may be short of the target when a hill is in
// the way.

import 'dart:math' as math;

import 'package:ent_flutter/ent_flutter.dart';

/// A rocket in a [VoxelWorld], in the world's own coordinates, as a child of the world.
class Rocket extends Object3D {
  /// A rocket leaving [from] along [barrel] (a direction) for [target], both points in the world's coordinates.
  Rocket(this.world, Vector3 from, Vector3 barrel, this.target) {
    velocity
      ..copy(barrel)
      ..normalize()
      ..multiplyScalar(speed);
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

  /// How fast it flies, in voxels per second.
  static const speed = 24.0;

  /// How long it flies straight along the barrel before it turns, in seconds.
  static const straight = 0.12;

  /// How fast it turns once it may, in radians per second, and how much faster each second after that.
  static const turning = 4.0;
  static const tightening = 12.0;

  /// How long it may fly at all, in seconds, before it counts as lost.
  static const fuel = 8.0;

  final VoxelWorld world;

  /// Where it is going, in the world's coordinates.
  final Vector3 target;

  /// Its velocity, in voxels per second.
  final Vector3 velocity = Vector3();

  /// How long it has flown, in seconds.
  double age = 0;

  /// Whether it still steers for [target]: until it passes it, once it has had it ahead.
  bool homing = true;

  // How near it has come to the target since it had it ahead, or `null` before that.
  double? _nearest;

  /// Whether it has run out of fuel or fallen out of the world without hitting anything.
  bool lost = false;

  /// Flies on by [delta] seconds and returns the centre of the voxel it ran into, in the world's coordinates, or `null`
  /// while it flies on. The world's matrix must be current.
  Vector3? fly(double delta) {
    age += delta;

    if (age > straight && homing) {
      steer((turning + tightening * (age - straight)) * delta);
      _follow();
    }

    final step = velocity.clone().multiplyScalar(delta);
    final hit = world.pick(Ray(world.localToWorld(position.clone()), step.clone().normalize()), far: step.length());

    if (hit != null) {
      return Vector3(hit.x + 0.5, hit.y + 0.5, hit.z + 0.5);
    }

    position.add(step);
    lost = position.y < -10 || age > fuel;
    _turn();
    return null;
  }

  /// Turns its velocity toward [target] by up to [angle] radians, keeping its speed.
  void steer(double angle) {
    final heading = velocity.clone().normalize();
    final wanted = target.clone().sub(position).normalize();
    final axis = heading.clone().cross(wanted);

    // Heading straight away from the target, any axis square to the heading turns it; take a level one.
    if (axis.length() < 1e-6) {
      axis.set(-heading.z, 0, heading.x);

      if (axis.length() < 1e-6) {
        axis.set(1, 0, 0);
      }
    }

    velocity.applyAxisAngle(axis.normalize(), math.min(angle, heading.angleTo(wanted)));
  }

  // Notes when the target is ahead (within about 10°) and, from then on, how near it is; once it is farther than the
  // nearest it has been, it has been passed, and the rocket stops steering.
  void _follow() {
    final distance = position.distanceTo(target);

    if (_nearest == null && velocity.angleTo(target.clone().sub(position)) < 0.2) {
      _nearest = distance;
    }

    if (_nearest == null) {
      return;
    }

    if (distance > _nearest! + 1e-6) {
      homing = false;
    }

    _nearest = math.min(_nearest!, distance);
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
