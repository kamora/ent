// Flat voxel clouds that drift across a landscape on the wind and cast their shadows on it. They stand clear of the
// fog, as the sky does.

import 'dart:math' as math;

import 'package:ent_flutter/ent_flutter.dart';

/// [count] clouds over a landscape of [size] by [size] columns, at heights from [height], shaped by [random]; each is
/// its own small voxel world, in the landscape's coordinates.
class Clouds extends Object3D {
  Clouds(this.size, math.Random random, {int count = 9, double height = 28}) {
    for (var k = 0; k < count; k++) {
      final cloud = VoxelWorld(palette: palette, material: material)
        ..position.set(
          random.nextDouble() * (size + 2 * margin) - margin,
          height + random.nextDouble() * 8,
          random.nextDouble() * size,
        );
      _shape(cloud, random);
      cloud
        ..update()
        ..traverse((object) => object.castShadow = object is Mesh);
      add(cloud);
    }
  }

  /// White on top, grey underneath.
  static const palette = [0x000000, 0xd6dee8, 0xfafbfc];

  /// The material every cloud shares: unlit, so only its two shades show, and without fog.
  final Material material = MeshBasicMaterial({'vertexColors': true, 'fog': false});

  /// How far past the landscape's sides a cloud drifts before it comes back on the other side.
  static const margin = 24.0;

  /// The wind, in voxels per second along x.
  static const wind = 1.5;

  final int size;

  /// Moves every cloud on by [delta] seconds of wind.
  void drift(double delta) {
    for (final cloud in children) {
      cloud.position.x += wind * delta;

      if (cloud.position.x > size + margin) {
        cloud.position.x -= size + 2 * margin;
      }
    }
  }

  // A flattened, lumpy ball 12 to 20 voxels across, about half as deep and 3 to 5 high, around its world's origin.
  static void _shape(VoxelWorld cloud, math.Random random) {
    final rx = 6 + random.nextDouble() * 4;
    final ry = 1.5 + random.nextDouble();
    final rz = 3 + random.nextDouble() * 3;

    for (var i = -rx.ceil(); i <= rx.ceil(); i++) {
      for (var j = -ry.ceil(); j <= ry.ceil(); j++) {
        for (var k = -rz.ceil(); k <= rz.ceil(); k++) {
          // The distance from the center on the ellipsoid's scale, roughened.
          if (math.sqrt(i * i / (rx * rx) + j * j / (ry * ry) + k * k / (rz * rz)) + random.nextDouble() * 0.25 > 1) {
            continue;
          }

          cloud.setVoxel(i, j, k, j > 0 ? 2 : 1);
        }
      }
    }
  }
}
