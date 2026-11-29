// A character made of boxes that walks the landscape: it stands on the top voxel under it, climbs a step of one voxel,
// is stopped by anything higher and falls where the ground has been blown away, down to the bedrock.

import 'dart:math' as math;

import 'package:ent_flutter/ent_flutter.dart';

/// A walker on a [VoxelWorld] of [size] by [size] columns, in the world's own coordinates: one voxel is one unit, its
/// feet at [position].
class Character extends Object3D {
  Character(this.world, this.size) {
    final shirt = MeshStandardMaterial({'color': 0x2f8f9d, 'roughness': 0.8});
    final skin = MeshStandardMaterial({'color': 0xf0c8a0, 'roughness': 0.9});
    final trousers = MeshStandardMaterial({'color': 0x34364a, 'roughness': 0.9});

    Mesh box(double width, double height, double depth, Material material, double x, double y, double z) {
      return Mesh(BoxGeometry(width, height, depth), material)..position.set(x, y, z);
    }

    // Each limb hangs from a pivot at its top, so turning the pivot swings it.
    Object3D limb(double width, double height, Material material, double x, double y) {
      return Object3D()
        ..position.set(x, y, 0)
        ..add(box(width, height, width, material, 0, -height / 2, 0));
    }

    legs = [limb(0.32, 0.8, trousers, -0.18, 0.8), limb(0.32, 0.8, trousers, 0.18, 0.8)];
    arms = [limb(0.24, 0.7, shirt, -0.48, 1.55), limb(0.24, 0.7, shirt, 0.48, 1.55)];
    body
      ..add(box(0.72, 0.8, 0.42, shirt, 0, 1.2, 0))
      ..add(box(0.56, 0.56, 0.56, skin, 0, 1.9, 0))
      ..add(box(0.58, 0.16, 0.58, trousers, 0, 2.2, 0));

    for (final part in [...legs, ...arms]) {
      body.add(part);
    }

    add(body);
  }

  /// How fast it walks, in voxels per second.
  static const speed = 7.0;

  /// The speed a jump starts with, and gravity, in voxels per second (squared).
  static const jumpSpeed = 11.0;
  static const gravity = 32.0;

  /// The half width it takes up, and the height of the space it needs.
  static const radius = 0.3;
  static const height = 2;

  final VoxelWorld world;

  final double size;

  /// The figure, turned to face where it walks while [position] stays at its feet.
  final Object3D body = Object3D();

  late final List<Object3D> legs;
  late final List<Object3D> arms;

  /// Its vertical speed, and whether it stands on something.
  double fall = 0;
  bool grounded = false;

  double _stride = 0;

  /// Puts it on the ground at the column ([x], [z]).
  void place(double x, double z) {
    position.set(x, ground(x, z, 255).toDouble(), z);
    fall = 0;
    grounded = true;
  }

  /// The corners of the space it takes up, around its feet.
  static const corners = [(-radius, -radius), (radius, -radius), (-radius, radius), (radius, radius)];

  /// The height of the ground it stands on with its feet at ([x], [z]), at [top] or below: one above the highest solid
  /// voxel under any of its corners.
  int ground(double x, double z, int top) {
    var highest = 0;

    for (final (dx, dz) in corners) {
      for (var y = top; y >= highest; y--) {
        if (world.getVoxel((x + dx).floor(), y, (z + dz).floor()) != 0) {
          highest = y + 1;
          break;
        }
      }
    }

    return highest;
  }

  /// Whether the space it needs, with its feet at ([x], [y], [z]), holds a solid voxel.
  bool blocked(double x, double y, double z) {
    for (final (dx, dz) in corners) {
      for (var k = 0; k < height; k++) {
        if (world.getVoxel((x + dx).floor(), y.floor() + k, (z + dz).floor()) != 0) {
          return true;
        }
      }
    }

    return false;
  }

  /// Moves by [delta] seconds: [direction] is where to walk (its length up to 1, along x and z), [jump] starts a jump
  /// from the ground.
  void step(double delta, Vector2 direction, bool jump) {
    final moving = direction.length() > 0.01;

    if (moving) {
      walk(direction.x * speed * delta, 0);
      walk(0, direction.y * speed * delta);
      body.rotation.y = math.atan2(direction.x, direction.y);
    }

    if (jump && grounded) {
      fall = jumpSpeed;
      grounded = false;
    }

    fall -= gravity * delta;

    final y = position.y + fall * delta;

    // Landing: the feet would go into the ground under them.
    final floor = math.max(ground(position.x, position.z, position.y.floor()), 0);

    if (y <= floor) {
      position.y = floor.toDouble();
      fall = 0;
      grounded = true;
    } else if (fall > 0 && blocked(position.x, y, position.z)) {
      fall = 0;
    } else {
      position.y = y;
      grounded = false;
    }

    // Arms and legs swing against each other while it walks, and settle when it stops.
    _stride = moving ? _stride + delta * 10 : 0;

    final swing = math.sin(_stride) * 0.7;

    legs[0].rotation.x = swing;
    legs[1].rotation.x = -swing;
    arms[0].rotation.x = -swing;
    arms[1].rotation.x = swing;
  }

  /// Walks by ([dx], [dz]) unless something higher than a step is in the way; a step of one voxel is climbed.
  void walk(double dx, double dz) {
    final x = (position.x + dx).clamp(radius, size - radius).toDouble();
    final z = (position.z + dz).clamp(radius, size - radius).toDouble();

    if (!blocked(x, position.y, z)) {
      position
        ..x = x
        ..z = z;
      return;
    }

    if (grounded && !blocked(x, position.y + 1, z)) {
      position
        ..x = x
        ..y = position.y.floorToDouble() + 1
        ..z = z;
    }
  }
}
