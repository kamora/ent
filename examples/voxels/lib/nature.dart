// Trees and rocks grown into a voxel landscape: they are its own voxels, so a blast breaks them like the ground and the
// character walks around them.

import 'dart:math' as math;

import 'package:ent_flutter/ent_flutter.dart';

/// The palette indices [plant] fills with.
class Nature {
  const Nature({required this.trunk, required this.leaves, required this.stone, required this.grass});

  /// Bark, two shades of leaves (dark, light) and two of stone (dark, light).
  final int trunk;
  final (int, int) leaves;
  final (int, int) stone;

  /// The ground trees grow on: the palette indices of grass.
  final Set<int> grass;

  /// Grows [trees] trees on grass and scatters [rocks] rocks on any ground of the [size] by [size] columns of [world],
  /// placed by [random], keeping [clear] columns free around ([cx], [cz]).
  void plant(
    VoxelWorld world,
    int size,
    math.Random random, {
    int trees = 60,
    int rocks = 40,
    required int cx,
    required int cz,
    int clear = 6,
  }) {
    // A random column at least 4 from the edges and outside the clear square, with its top: the height of the ground
    // and the index of the voxel there.
    (int, int, int, int) spot() {
      while (true) {
        final x = 4 + random.nextInt(size - 8);
        final z = 4 + random.nextInt(size - 8);

        if ((x - cx).abs() < clear && (z - cz).abs() < clear) {
          continue;
        }

        var y = 63;

        while (y > 0 && world.getVoxel(x, y, z) == 0) {
          y--;
        }

        return (x, y + 1, z, world.getVoxel(x, y, z));
      }
    }

    for (var placed = 0; placed < trees;) {
      final (x, y, z, ground) = spot();

      if (!grass.contains(ground)) {
        continue;
      }

      tree(world, x, y, z, random);
      placed++;
    }

    for (var k = 0; k < rocks; k++) {
      final (x, y, z, _) = spot();
      rock(world, x, y, z, random);
    }
  }

  /// A tree standing at ([x], [y], [z]): a trunk 4 to 6 high under a lumpy crown of leaves.
  void tree(VoxelWorld world, int x, int y, int z, math.Random random) {
    final height = 4 + random.nextInt(3);
    for (var k = 0; k < height; k++) {
      world.setVoxel(x, y + k, z, trunk);
    }

    blob(world, x, y + height, z, 2 + random.nextDouble() * 1.2, random, leaves, keep: trunk);
  }

  /// A rock half sunk at ([x], [y], [z]), 1 to 2 voxels across each way.
  void rock(VoxelWorld world, int x, int y, int z, math.Random random) {
    blob(world, x, y, z, 1 + random.nextDouble(), random, stone);
  }

  /// Fills a rough ball of [radius] around ([x], [y], [z]) with the two [shades], the light one on top, leaving voxels
  /// of [keep] as they are; its surface is roughened by [random].
  void blob(VoxelWorld world, int x, int y, int z, double radius, math.Random random, (int, int) shades, {int? keep}) {
    final reach = radius.ceil();

    for (var i = -reach; i <= reach; i++) {
      for (var j = -reach; j <= reach; j++) {
        for (var k = -reach; k <= reach; k++) {
          // The distance from the center, roughened.
          if (math.sqrt(i * i + j * j + k * k) + random.nextDouble() * 0.6 > radius + 0.3) {
            continue;
          }

          if (world.getVoxel(x + i, y + j, z + k) == keep) {
            continue;
          }

          world.setVoxel(x + i, y + j, z + k, j > 0 ? shades.$2 : shades.$1);
        }
      }
    }
  }
}
