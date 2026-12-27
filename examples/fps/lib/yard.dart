import 'dart:math' as math;

import 'package:ent_flutter/ent_flutter.dart';

/// An industrial yard laid out from the pieces of the PSX Industrial Environment Asset Pack (godgoldfear, CC BY 4.0):
/// a yard 64 by 80 metres with warehouses along its east and north sides, facing in, and containers, tanks, a pipe
/// rack, barrels and crates between. A concrete wall closes it all in, one rectangle round every building, touching
/// none. The asphalt runs on past it into the fog, out of reach.
class Yard extends Group {
  /// Lays the yard out from [kit], the pack's scene, whose pieces stand in rows, each at its own place.
  Yard(this.kit) {
    // The pack's materials say fully metallic, which leaves them black but for the sun's highlights; they are drawn as
    // painted, rough surfaces instead.
    kit.traverse((object) {
      if (object is Mesh) {
        (object.material as MeshStandardMaterial).metalness = 0;
      }
    });
    kit.updateMatrixWorld(true);

    // Asphalt 144 by 176 metres, well past the backs of the warehouses.
    for (var x = -4; x <= 4; x++) {
      for (var z = -5; z <= 5; z++) {
        put('Alphalt_Floor', x * 16.0, z * 16.0);
      }
    }

    // East: warehouses facing west, onto the yard.
    row(['Building_1', 'Building_2', 'Building_3', 'Building_8'], from: -40, side: 32, facing: 0);

    // North: warehouses facing south, and a chimney behind.
    row(['Building_10', 'Building_11', 'Building_12'], from: -32, side: -40, facing: math.pi / 2);

    // Between them and the east row, a chimney behind.
    put('Cooling_tower', 26, -45);

    // South: the old gate, roadblocks across it.
    put('Roadblock', 2.5, 40.5);
    put('Roadblock', 5.2, 40.5);
    put('Roadblock', 7.4, 40.5);

    // The wall round it all, one closed rectangle with every building inside and clear of it: past the back of the
    // last warehouse on the east and of the first on the north, and past the side of that one on the west, too close
    // behind them for anyone to squeeze through; on the south, behind the old gate.
    for (final (x1, z1, x2, z2) in [
      (-32.8, -78.3, -32.8, 41.5),
      (-32.8, 41.5, 63.4, 41.5),
      (63.4, 41.5, 63.4, -78.3),
      (63.4, -78.3, -32.8, -78.3),
    ]) {
      wall(x1, z1, x2, z2);
      put('Wall_column', x1, z1);
    }

    // A red barn and two small sheds along the wall, a transformer near the gate.
    put('Building_7', -26, 8);
    put('Building_5', -27, -30, facing: math.pi / 2);
    put('Building_13', -24, 30, facing: math.pi / 2);

    // Containers, one stacked on another, by the barn.
    put('Cargo_1_close', -12, -18, facing: math.pi / 2);
    put('Cargo_1_open', -8.5, -18, facing: math.pi / 2);
    put('Cargo_1_close', -12, -18, up: 3, facing: math.pi / 2 + 0.06);
    put('Cargo_1_close', 4, 22, facing: 0.3);
    put('Cargo_2_full', -14, 24);
    put('Cargo_2_empty', -14, 20.5, facing: 0.1);

    // A tank farm in the north-east corner, with the pipe rack running past it.
    put('Liquid_reservoir_1', 16, -26);
    put('Liquid_reservoir_2', 6, -32);
    put('Liquid_reservoir_2', 8.5, -33.5);
    // The pack's pipe pieces that stand on the ground by themselves, as it lays them out side by side; its elbows,
    // vents and the column in three parts join onto nothing here, and would hang in the air.
    final pipes = group(
      const ['Pipes_arch', 'Pipes_horizontal_long', 'Pipes_horizontal_short', 'Pipes_support'],
      6,
      -14,
    );

    // The arch comes out of the ground: sunk so its open ends are under the asphalt, its legs clamped to a support
    // tower each, on the side away from the long run (in the pack's metres: the legs' clamps reach out to x 30.35, the
    // legs stand at z -35.9 and -30.1).
    pipes.getObjectByName('Pipes_arch')!.position.y -= 1;

    for (final leg in [-35.9, -30.1]) {
      pipes.add(
        standing('Pipes_support')
          ..position.set(30.35 + 0.42, 0, leg)
          ..rotation.y = math.pi / 2,
      );
    }

    // Barrels, crates, pallets and sacks in the middle, for cover.
    for (final (k, (x, z)) in [(-2.0, 2.0), (-1.3, 2.5), (-2.2, 3.0), (-1.4, 3.4), (12.0, 10.0), (12.7, 9.6)].indexed) {
      put('Barrel_${k % 3 + 1}', x, z, facing: k * 1.3);
    }

    put('Box_wide_wood', 0.5, 2.6, facing: 0.2);
    put('Box_wood', 0.2, 4.2, facing: 0.6);
    put('Box_wood', 0.4, 2.6, up: 0.7, facing: 0.3);
    put('Palet_stack', -6, 10);
    put('Palet_single', -3.6, 10.5, facing: 0.4);
    put('Bags_1', 10, 14);
    put('Bags_2', 13, 14.5, facing: 0.2);
    put('Roadblock', -4, -6, facing: 0.1);
    put('Roadblock', 8, 0, facing: -0.3);

    // A generator and cabinets against the warehouses, vents on the barn's wall.
    put('Generator', 28, 2, facing: math.pi / 2);
    put('Metal_cabinet_1', 30.6, 6);
    put('Metal_cabinet_2', 30.6, 7.4);
    put('Ventilation_1', -21.2, 6, up: 1.2, facing: -math.pi / 2);

    for (final object in children) {
      object.traverse((part) {
        part
          ..castShadow = true
          ..receiveShadow = true;
      });
    }
  }

  final Object3D kit;

  /// Adds a copy of the pack's piece [name], standing on the ground (or [up] metres above it) with the middle of its
  /// footprint at [x], [z], turned by [facing] around the vertical.
  Object3D put(String name, double x, double z, {double up = 0, double facing = 0}) {
    final holder = standing(name)
      ..position.set(x, up, z)
      ..rotation.y = facing;
    add(holder);
    return holder;
  }

  /// A copy of the pack's piece [name] in a holder named for it, the middle of its footprint at the holder's origin and
  /// its foot on the holder's ground.
  Object3D standing(String name) {
    final piece = kit.getObjectByName(name)!.clone()..position.set(0, 0, 0);
    final holder = Group()
      ..name = name
      ..add(piece);
    holder.updateMatrixWorld(true);
    final box = Box3().setFromObject(piece);
    final center = box.getCenter(Vector3());
    piece.position.set(-center.x, -box.min.y, -center.z);
    return holder;
  }

  /// Adds copies of the pack's pieces [names] as the pack lays them out together, each on the ground, moved so the
  /// middle of their footprint is at [x], [z].
  Object3D group(List<String> names, double x, double z) {
    final holder = Group()..name = 'Pipes';

    for (final name in names) {
      holder.add(kit.getObjectByName(name)!.clone());
    }

    holder.updateMatrixWorld(true);

    // Each on the ground: the pack has them at slightly different heights.
    for (final piece in holder.children) {
      piece.position.y -= Box3().setFromObject(piece).min.y;
    }

    holder.updateMatrixWorld(true);
    final center = Box3().setFromObject(holder).getCenter(Vector3());
    holder.position.set(x - center.x, 0, z - center.z);
    add(holder);
    return holder;
  }

  /// A concrete wall on the ground from [x1], [z1] to [x2], [z2]: panels stretched alike to fit, no further than 4.6
  /// metres apart, a column between each two; the ends are left to the caller.
  void wall(double x1, double z1, double x2, double z2) {
    final length = math.sqrt((x2 - x1) * (x2 - x1) + (z2 - z1) * (z2 - z1));
    final count = (length / 4.6).ceil();
    final facing = math.atan2(-(z2 - z1), x2 - x1);

    for (var k = 0; k < count; k++) {
      final t = (k + 0.5) / count;
      put('Wall', x1 + (x2 - x1) * t, z1 + (z2 - z1) * t, facing: facing).scale.x = length / count / 4.03;
    }

    for (var k = 1; k < count; k++) {
      final t = k / count;
      put('Wall_column', x1 + (x2 - x1) * t, z1 + (z2 - z1) * t);
    }
  }

  /// Puts [names] side by side along a line of the yard, 2 metres apart, from [from]: along z at x = [side] when
  /// [facing] is 0 (fronts to the west), along x at z = [side] otherwise, each set back so its front is on the line.
  void row(List<String> names, {required double from, required double side, required double facing}) {
    var at = from;

    for (final name in names) {
      final size = Box3().setFromObject(kit.getObjectByName(name)!).getSize(Vector3());

      // Its width along the row and depth back from it, turned or not.
      final width = size.z;
      final depth = size.x;

      if (facing == 0) {
        put(name, side + depth / 2, at + width / 2, facing: facing);
      } else {
        put(name, at + width / 2, side - depth / 2, facing: facing);
      }

      at += width + 2;
    }
  }
}
