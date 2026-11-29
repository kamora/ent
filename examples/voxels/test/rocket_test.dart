import 'package:ent_flutter/ent_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxels/rocket.dart';

void main() {
  late VoxelWorld world;

  // Ground 10 voxels deep over 48 by 48 columns; its top is at 10.
  setUp(() {
    world = VoxelWorld(palette: const [0, 0x808080]);

    for (var x = 0; x < 48; x++) {
      for (var z = 0; z < 48; z++) {
        for (var y = 0; y < 10; y++) {
          world.setVoxel(x, y, z, 1);
        }
      }
    }

    world.updateMatrixWorld();
  });

  /// Flies [rocket] at 60 frames a second until it hits something or is lost, for up to 5 seconds.
  Vector3? flight(Rocket rocket) {
    for (var k = 0; k < 300; k++) {
      final hit = rocket.fly(1 / 60);

      if (hit != null || rocket.lost) {
        return hit;
      }
    }

    return null;
  }

  for (final (name, target) in [('near', Vector3(9, 10, 6)), ('far', Vector3(40, 10, 36))]) {
    test('a rocket thrown $name comes down on its target', () {
      final hit = flight(Rocket(world, Vector3(4, 11.7, 4), target));

      expect(hit, isNotNull);
      expect(hit!.x, closeTo(target.x, 1));
      expect(hit.z, closeTo(target.z, 1));
      expect(hit.y, 9.5);
    });
  }

  test('a wall in the way stops it', () {
    for (var z = 0; z < 48; z++) {
      for (var y = 10; y < 30; y++) {
        world.setVoxel(20, y, z, 1);
      }
    }

    final hit = flight(Rocket(world, Vector3(4, 11.7, 10), Vector3(40, 10, 10)));

    expect(hit, isNotNull);
    expect(hit!.x, 20.5);
  });

  test('it points along its flight', () {
    final rocket = Rocket(world, Vector3(4, 11.7, 4), Vector3(40, 10, 4))..fly(1 / 60);
    final nose = Vector3(0, 0, 1).applyQuaternion(rocket.quaternion);

    expect(nose.dot(rocket.velocity.clone().normalize()), closeTo(1, 1e-6));
  });

  test('one thrown into the sky beyond the ground falls out of the world', () {
    final rocket = Rocket(world, Vector3(4, 11.7, 4), Vector3(200, 10, 4));

    expect(flight(rocket), isNull);
    expect(rocket.lost, isTrue);
  });
}
