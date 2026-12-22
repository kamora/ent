part of '../../ent.dart';

/// Moves [object] through a [VoxelWorld] as a walker, Ent's own design (not part of the reference): an upright box
/// [radius] wide on each side of its feet along x and z and [height] voxels tall, falling under [gravity]. The object's
/// position is its feet, in the world's grid units (the voxel (x, y, z) fills x to x + 1, and so on), so it is usually
/// the world's child or shares its transform.
///
/// It stands on the highest solid voxel under any corner of its box, and any solid voxel in the space the box takes up
/// stops it. Walking on the ground, it climbs a step up to [step] voxels high on its own; anything higher it has to
/// [jump] onto. With [bounds], its feet keep to that area of x (the box's x) and z (its y), its radius inside.
/// [move] moves it, usually every frame.
class VoxelWalker {
  VoxelWalker(
    this.world,
    this.object, {
    this.radius = 0.3,
    this.height = 2,
    this.gravity = 32,
    this.step = 0,
    this.bounds,
  });

  final VoxelWorld world;

  final Object3D object;

  /// Half its width along x and z, and its height, in voxels.
  final double radius;
  final int height;

  /// How fast its vertical speed falls, in voxels per second squared.
  final double gravity;

  /// The highest step it climbs without jumping, in voxels.
  final int step;

  /// The area its feet keep to, as (x, z), or `null` for none.
  final Box2? bounds;

  /// Its vertical speed, in voxels per second, upward positive.
  double rise = 0;

  /// Whether it stands on something.
  bool grounded = false;

  /// Puts its feet on the ground at the column ([x], [z]), on the highest solid voxel at [top] or below, standing still.
  void place(double x, double z, {int top = 255}) {
    object.position.set(x, ground(x, z, top).toDouble(), z);
    rise = 0;
    grounded = true;
  }

  /// Starts a jump at [speed] voxels per second, when it stands on something; returns whether it jumped.
  bool jump(double speed) {
    if (!grounded) {
      return false;
    }

    rise = speed;
    grounded = false;
    return true;
  }

  /// Moves it by [delta] seconds: walks ([dx], [dz]) voxels, first along x, then along z, then rises or falls.
  void move(double delta, double dx, double dz) {
    final position = object.position;

    walk(dx, 0);
    walk(0, dz);
    rise -= gravity * delta;

    // Landing: its feet would go into the ground under them, however far it fell in this step.
    final y = position.y + rise * delta;
    final floor = math.max(ground(position.x, position.z, position.y.floor()), 0);

    if (y <= floor) {
      position.y = floor.toDouble();
      rise = 0;
      grounded = true;
      return;
    }

    // Its head would go into a voxel above.
    if (rise > 0) {
      if (blocked(position.x, y, position.z)) {
        rise = 0;
        return;
      }
    }

    position.y = y;
    grounded = false;
  }

  /// Walks by ([dx], [dz]) unless anything is in the way, climbing a step up to [step] high when it stands on the
  /// ground and its box fits there, head included.
  void walk(double dx, double dz) {
    final position = object.position;
    var x = position.x + dx;
    var z = position.z + dz;
    final area = bounds;

    if (area != null) {
      x = x.clamp(area.min.x + radius, area.max.x - radius).toDouble();
      z = z.clamp(area.min.y + radius, area.max.y - radius).toDouble();
    }

    if (!blocked(x, position.y, z)) {
      position
        ..x = x
        ..z = z;
      return;
    }

    if (!grounded) {
      return;
    }

    for (var k = 1; k <= step; k++) {
      if (!blocked(x, position.y + k, z)) {
        position.set(x, position.y + k, z);
        return;
      }
    }
  }

  /// The height of the ground under its feet at ([x], [z]), at [top] or below: one above the highest solid voxel under
  /// any corner of its box, 0 where there is none.
  int ground(double x, double z, int top) {
    var highest = 0;

    for (final cx in [x - radius, x + radius]) {
      for (final cz in [z - radius, z + radius]) {
        for (var y = top; y >= highest; y--) {
          if (world.getVoxel(cx.floor(), y, cz.floor()) != 0) {
            highest = y + 1;
            break;
          }
        }
      }
    }

    return highest;
  }

  /// Whether the space its box takes up, with its feet at ([x], [y], [z]), holds a solid voxel.
  bool blocked(double x, double y, double z) {
    for (final cx in [x - radius, x + radius]) {
      for (final cz in [z - radius, z + radius]) {
        for (var k = 0; k < height; k++) {
          if (world.getVoxel(cx.floor(), y.floor() + k, cz.floor()) != 0) {
            return true;
          }
        }
      }
    }

    return false;
  }
}
