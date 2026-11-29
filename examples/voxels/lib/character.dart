// A character made of voxels that walks the landscape: it stands on the top voxel under it, is stopped by anything
// higher (a block one higher it has to jump onto) and falls where the ground has been blown away, down to the bedrock.
// It has health, which long falls (but not into water), nearby blasts and staying in the water too long take away.

import 'dart:math' as math;

import 'package:ent_flutter/ent_flutter.dart';
import 'package:flutter/foundation.dart';

/// A walker on a [VoxelWorld] of [size] by [size] columns, in the world's own coordinates: one voxel is one unit, its
/// feet at [position].
class Character extends Object3D {
  Character(this.world, this.size, {this.sea = double.negativeInfinity}) {
    final figure = VoxelWorld(palette: palette);
    final parts = [for (var k = 0; k < 4; k++) VoxelWorld(palette: palette)];

    // Each part holds its voxels at the figure's coordinates, moved so its pivot sits at its parent's origin: the
    // figure's feet for the torso and head, the hip or shoulder for a limb, so turning the pivot swings it.
    Object3D pivot(VoxelWorld part, double x, double y) {
      part
        ..scale.setScalar(voxel)
        ..position.set(-5 * voxel - x, -y, -3 * voxel);
      return Object3D()
        ..position.set(x, y, 0)
        ..add(part);
    }

    _draw(figure, parts);
    legs = [pivot(parts[0], -0.15, 0.8), pivot(parts[1], 0.15, 0.8)];
    arms = [pivot(parts[2], -0.4, 1.5), pivot(parts[3], 0.4, 1.5)];
    body.add(pivot(figure, 0, 0));

    for (final part in [...legs, ...arms]) {
      body.add(part);
    }

    for (final part in [figure, ...parts]) {
      part.update();
      part.traverse((object) => object.castShadow = object is Mesh);
    }

    add(body);
  }

  /// The side of one of its voxels: the figure is 10 voxels wide, 20 tall and 6 deep, facing +z.
  static const voxel = 0.1;

  /// Skin, hair, shirt, collar, belt, trousers, boots, eyes, the launcher's tube, buckle and the launcher's metal.
  static const palette = [
    0x000000,
    0xf0c8a0,
    0x4a3020,
    0x2f8f9d,
    0x24707b,
    0x6b4a2a,
    0x34364a,
    0x2a221c,
    0x1a1a22,
    0x56643f,
    0xd8b040,
    0x2a2c2e,
  ];

  /// Where a rocket leaves the launcher, in the world's coordinates, as the figure faces now: the middle of the
  /// barrel's open end, on the middle of its back and above its head, at (0, 2.2, -0.35) from its feet while it
  /// faces +z.
  Vector3 muzzle() {
    return Vector3(0, 2.2, -0.35)
      ..applyAxisAngle(Vector3(0, 1, 0), body.rotation.y)
      ..add(position);
  }

  /// Which way the barrel points: straight up, whichever way the figure faces.
  Vector3 get barrel => Vector3(0, 1, 0);

  // Fills the torso, head and launcher into [figure] and the legs, then the arms (its right first) into [parts], in the
  // figure's voxels: x from 0 at its right side to 9 at its left, y from 0 at the feet to 19, z from 0 at the back to 5
  // (the launcher stands against its back, from -2 to 0, and up to 21).
  static void _draw(VoxelWorld figure, List<VoxelWorld> parts) {
    void fill(VoxelWorld world, int value, (int, int) x, (int, int) y, (int, int) z) {
      for (var i = x.$1; i <= x.$2; i++) {
        for (var j = y.$1; j <= y.$2; j++) {
          for (var k = z.$1; k <= z.$2; k++) {
            world.setVoxel(i, j, k, value);
          }
        }
      }
    }

    // Legs: trousers over boots with a toe.
    for (final (leg, left) in [(parts[0], 2), (parts[1], 5)]) {
      fill(leg, 6, (left, left + 2), (2, 7), (1, 3));
      fill(leg, 7, (left, left + 2), (0, 1), (1, 4));
    }

    // The torso: a shirt with a belt and buckle, and a collar.
    fill(figure, 3, (2, 7), (9, 13), (1, 4));
    fill(figure, 5, (2, 7), (8, 8), (1, 4));
    fill(figure, 10, (4, 5), (8, 8), (5, 5));
    fill(figure, 4, (3, 6), (14, 14), (1, 4));

    // The launcher: a thick upright barrel against the middle of its back, rising past the back of its head and above
    // it, with metal rings at both ends.
    fill(figure, 9, (3, 6), (9, 20), (-2, 0));
    fill(figure, 11, (3, 6), (8, 8), (-2, 0));
    fill(figure, 11, (3, 6), (21, 21), (-2, 0));

    // The head: skin with eyes in front and hair on top and behind.
    fill(figure, 1, (2, 7), (15, 19), (1, 5));
    fill(figure, 2, (2, 7), (19, 19), (0, 5));
    fill(figure, 2, (2, 7), (15, 18), (0, 1));
    fill(figure, 2, (2, 2), (17, 18), (2, 3));
    fill(figure, 2, (7, 7), (17, 18), (2, 3));
    fill(figure, 8, (3, 3), (17, 17), (5, 5));
    fill(figure, 8, (6, 6), (17, 17), (5, 5));

    // Arms: sleeves down to the hands.
    for (final (arm, left) in [(parts[2], 0), (parts[3], 8)]) {
      fill(arm, 3, (left, left + 1), (9, 14), (2, 3));
      fill(arm, 1, (left, left + 1), (8, 8), (2, 3));
    }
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

  /// The water's surface, in the world's coordinates: with its feet under it, it is in the water.
  final double sea;

  /// How long it has been in the water without getting out, in seconds.
  double wet = 0;

  /// How long it can stay in the water before it starts to drown, in seconds, and how much health it loses each second
  /// after that (5% of [fullHealth]).
  static const breath = 3.0;
  static const drowning = 5.0;

  /// The figure, turned to face where it walks while [position] stays at its feet.
  final Object3D body = Object3D();

  late final List<Object3D> legs;
  late final List<Object3D> arms;

  /// Its vertical speed, and whether it stands on something.
  double fall = 0;
  bool grounded = false;

  /// Its health, from [fullHealth] down to 0.
  final ValueNotifier<double> health = ValueNotifier(fullHealth);

  static const fullHealth = 100.0;

  /// The highest its feet have been since they left the ground: where a fall is measured from.
  double _peak = 0;

  double _stride = 0;

  /// The damage of a fall of [height] voxels: none up to 3, then 10 for each voxel more. The energy a landing has to
  /// take grows in step with the height (m·g·h), so the damage does too; 13 voxels or more is lethal.
  static double fallDamage(double height) => math.max(0, height - 3) * 10;

  /// The damage of a blast [distance] voxels away: 60 at its centre, falling off in a straight line to none from 10
  /// away.
  static double blastDamage(double distance) => 60 * math.max(0, 1 - distance / 10);

  /// Whether its health is gone.
  bool get dead => health.value <= 0;

  /// Called with the health it loses, each time it loses some.
  void Function(double lost)? onHurt;

  /// Takes [amount] off its health, down to 0.
  void hurt(double amount) {
    final lost = math.min(amount, health.value);

    if (lost <= 0) {
      return;
    }

    health.value -= lost;
    onHurt?.call(lost);
  }

  /// Puts it on the ground at the column ([x], [z]), with full health.
  void place(double x, double z) {
    position.set(x, ground(x, z, 255).toDouble(), z);
    fall = 0;
    grounded = true;
    _peak = position.y;
    wet = 0;
    health.value = fullHealth;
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

    // Landing: the feet would go into the ground under them. A landing from high enough hurts, unless it is in the
    // water.
    final floor = math.max(ground(position.x, position.z, position.y.floor()), 0);

    if (y <= floor) {
      if (!grounded && floor >= sea) {
        hurt(fallDamage(_peak - floor));
      }

      position.y = floor.toDouble();
      fall = 0;
      grounded = true;
    } else if (fall > 0 && blocked(position.x, y, position.z)) {
      fall = 0;
    } else {
      position.y = y;
      grounded = false;
    }

    _peak = grounded ? position.y : math.max(_peak, position.y);

    // In the water for longer than it can hold its breath, it drowns; getting out starts the count again.
    if (position.y < sea) {
      wet += delta;
      hurt(drowning * math.max(0, math.min(delta, wet - breath)));
    } else {
      wet = 0;
    }

    // Arms and legs swing against each other while it walks, and settle when it stops.
    _stride = moving ? _stride + delta * 10 : 0;

    final swing = math.sin(_stride) * 0.7;

    legs[0].rotation.x = swing;
    legs[1].rotation.x = -swing;
    arms[0].rotation.x = -swing;
    arms[1].rotation.x = swing;
  }

  /// Walks by ([dx], [dz]) unless anything is in the way: even a block one higher stops it, until it jumps onto it.
  void walk(double dx, double dz) {
    final x = (position.x + dx).clamp(radius, size - radius).toDouble();
    final z = (position.z + dz).clamp(radius, size - radius).toDouble();

    if (blocked(x, position.y, z)) {
      return;
    }

    position
      ..x = x
      ..z = z;
  }
}
