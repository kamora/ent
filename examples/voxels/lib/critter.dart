// A small creature of voxels that wanders the landscape on its own: it walks a while one way, stops to look about and
// sets off another way. It hops onto a block one higher, gives up on anything higher, and turns back from the water and
// from the edge of the world. A blast nearby throws it up and away, and it runs from there for a while.

import 'dart:math' as math;

import 'package:ent_flutter/ent_flutter.dart';

/// A wanderer on a [VoxelWorld] of [size] by [size] columns, in the world's own coordinates: one voxel is one unit, its
/// feet at [position].
class Critter extends Object3D {
  Critter(this.world, this.size, this.random, {this.sea = double.negativeInfinity}) {
    final figure = VoxelWorld(palette: palette);
    final parts = [for (var k = 0; k < 4; k++) VoxelWorld(palette: palette)];

    // Each part holds its voxels at the figure's coordinates, moved so its pivot sits at its parent's origin: the
    // figure's feet for the body, the hip for a leg, so turning the pivot swings it.
    Object3D pivot(VoxelWorld part, double x, double y, double z) {
      part
        ..scale.setScalar(voxel)
        ..position.set(-3 * voxel - x, -y, -5 * voxel - z);
      return Object3D()
        ..position.set(x, y, z)
        ..add(part);
    }

    _draw(figure, parts);
    legs = [
      pivot(parts[0], -0.2, 0.3, -0.3),
      pivot(parts[1], 0.2, 0.3, -0.3),
      pivot(parts[2], -0.2, 0.3, 0.2),
      pivot(parts[3], 0.2, 0.3, 0.2),
    ];
    body.add(pivot(figure, 0, 0, 0));

    for (final leg in legs) {
      body.add(leg);
    }

    for (final part in [figure, ...parts]) {
      part.update();
      part.traverse((object) => object.castShadow = object is Mesh);
    }

    add(body);
  }

  /// The side of one of its voxels: the figure is 6 voxels wide, 9 tall and 10 long, facing +z.
  static const voxel = 0.1;

  /// Wool, face, hooves and eyes.
  static const palette = [0x000000, 0xe6dfd0, 0x3b2f29, 0x2a2420, 0xf4efe4];

  // Fills the woolly body, head and ears into [figure] and a leg into each of [parts] (back right, back left, front
  // right, front left), in the figure's voxels: x from 0 at its right side to 5 at its left, y from 0 at the feet up,
  // z from 0 at the back to 9 at the nose.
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

    for (final (leg, x, z) in [(parts[0], 0, 1), (parts[1], 4, 1), (parts[2], 0, 6), (parts[3], 4, 6)]) {
      fill(leg, 3, (x, x + 1), (0, 2), (z, z + 1));
    }

    // The body, with a tuft on its back; the head in front, with eyes and ears.
    fill(figure, 1, (0, 5), (3, 6), (0, 7));
    fill(figure, 1, (1, 4), (7, 7), (2, 5));
    fill(figure, 2, (1, 4), (4, 7), (8, 9));
    fill(figure, 4, (1, 1), (6, 6), (9, 9));
    fill(figure, 4, (4, 4), (6, 6), (9, 9));
    fill(figure, 2, (0, 0), (7, 7), (8, 8));
    fill(figure, 2, (5, 5), (7, 7), (8, 8));
  }

  /// How fast it walks, in voxels per second, the speed its hops start with, and gravity, in voxels per second
  /// (squared): enough to hop a voxel up.
  static const speed = 2.5;
  static const hop = 9.0;
  static const gravity = 32.0;

  /// The half width it takes up, and the height of the space it needs.
  static const radius = 0.3;
  static const height = 1;

  /// How far a blast reaches it, in voxels: at its centre it throws it [kick] voxels per second up and [push] away, and
  /// less the farther it is, down to nothing at [reach]; then it runs away at [run] voxels per second for [fright]
  /// seconds.
  static const reach = 10.0;
  static const kick = 10.0;
  static const push = 12.0;
  static const run = 6.0;
  static const fright = 3.0;

  /// How long it walks one way, and how long it stands between walks, in seconds: from the first to the second.
  static const walks = (2.0, 5.0);
  static const rests = (1.0, 3.0);

  final VoxelWorld world;

  final double size;

  /// What decides where it goes and for how long.
  final math.Random random;

  /// The water's surface, in the world's coordinates: it turns back before stepping into the water.
  final double sea;

  /// The figure, turned to face where it walks while [position] stays at its feet.
  final Object3D body = Object3D();

  late final List<Object3D> legs;

  /// Moves it through [world]: stands, walks, hops and falls.
  late final VoxelWalker walker = VoxelWalker(
    world,
    this,
    radius: radius,
    height: height,
    gravity: gravity,
    bounds: Box2(Vector2(0, 0), Vector2(size, size)),
  );

  /// Whether it is walking now, and which way: the angle from +z towards +x.
  bool walking = false;
  double heading = 0;

  // Seconds left of the walk or rest it is in.
  double _left = 0;

  // How fast it walks now: its [speed], or faster while it runs from a blast.
  double _pace = speed;

  // Where a blast threw it, along x and z, in voxels per second: it wears off fast on the ground, slowly in the air.
  final Vector2 _thrown = Vector2();

  // Hops in a row that did not get it past what is in its way.
  int _hops = 0;

  double _stride = 0;

  /// Puts it on the ground at the column ([x], [z]), on the highest solid voxel at [top] or below, resting.
  void place(double x, double z, {int top = 255}) {
    walker.place(x, z, top: top);
    walking = false;
    _thrown.set(0, 0);
    _left = _between(rests);
  }

  double _between((double, double) range) {
    return range.$1 + random.nextDouble() * (range.$2 - range.$1);
  }

  /// Sets off walking towards [heading] (the angle from +z towards +x) for [seconds] at [pace] voxels per second, then
  /// rests.
  void walk(double heading, double seconds, {double pace = speed}) {
    walking = true;
    this.heading = heading;
    _left = seconds;
    _pace = pace;
    _hops = 0;
  }

  // Sets off a new way, on any side, for the rest of the walk, at the same pace.
  void _turn() {
    walk(random.nextDouble() * 2 * math.pi, _left, pace: _pace);
  }

  /// A blast at [center], in the world's coordinates: within [reach] of its middle it is thrown up and away, and runs.
  void blast(Vector3 center) {
    final distance = center.distanceTo(position.clone()..y += 0.5);

    if (distance >= reach) {
      return;
    }

    // Straight over it, the blast throws it any way.
    final away = Vector2(position.x - center.x, position.z - center.z);

    if (away.length() < 0.01) {
      away.set(math.sin(heading), math.cos(heading));
    }

    away.normalize();

    final strength = 1 - distance / reach;
    _thrown.copy(away).multiplyScalar(push * strength);
    walker
      ..rise = kick * strength
      ..grounded = false;
    walk(math.atan2(away.x, away.y), fright, pace: run);
  }

  /// Whether the column ([dx], [dz]) from its feet has ground at their level or below that stands out of the water:
  /// false where it is water and outside the world.
  bool dry(double dx, double dz) {
    final x = (position.x + dx).floor();
    final z = (position.z + dz).floor();

    for (var y = position.y.floor(); y + 1 >= sea && y >= 0; y--) {
      if (world.getVoxel(x, y, z) != 0) {
        return true;
      }
    }

    return false;
  }

  /// Moves by [delta] seconds: walks or rests, hops onto what is in its way, and turns at the water and the edge.
  void step(double delta) {
    _left -= delta;

    if (_left <= 0) {
      if (walking) {
        walking = false;
        _left = _between(rests);
      } else {
        walk(random.nextDouble() * 2 * math.pi, _between(walks));
      }
    }

    var dx = 0.0;
    var dz = 0.0;

    if (walking) {
      // The water or the edge a voxel ahead turns it round, unless it is in the water already and has to get out.
      if (position.y >= sea && !dry(math.sin(heading), math.cos(heading))) {
        heading += math.pi * (0.75 + random.nextDouble() * 0.5);
      }

      dx = math.sin(heading) * _pace * delta;
      dz = math.cos(heading) * _pace * delta;
    }

    dx += _thrown.x * delta;
    dz += _thrown.y * delta;
    _thrown.multiplyScalar(math.max(0, 1 - delta * (walker.grounded ? 10 : 0.5)));

    final before = Vector2(position.x, position.z);
    walker.move(delta, dx, dz);

    // Stopped on the ground by something in its way, it hops; after two hops that did not get it past, it turns away.
    if (Vector2(position.x, position.z).distanceTo(before) >= Vector2(dx, dz).length() / 2) {
      _hops = 0;
    } else if (walker.grounded) {
      _hops++;

      if (_hops > 2) {
        _turn();
      } else {
        walker.jump(hop);
      }
    }

    // It faces where it walks, turning there over a few frames.
    final turn = math.atan2(math.sin(heading - body.rotation.y), math.cos(heading - body.rotation.y));
    body.rotation.y += turn * math.min(1, delta * 8);

    // Its legs swing in pairs while it walks, and settle when it stops.
    _stride = walking ? _stride + delta * 14 * _pace / speed : 0;

    final swing = math.sin(_stride) * 0.6;

    legs[0].rotation.x = swing;
    legs[3].rotation.x = swing;
    legs[1].rotation.x = -swing;
    legs[2].rotation.x = -swing;
  }
}
