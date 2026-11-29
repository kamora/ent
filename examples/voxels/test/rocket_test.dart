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

  final up = Vector3(0, 1, 0);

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

  // Near, far, and right under the launcher, where it has to turn all the way round.
  for (final (name, target) in [
    ('near', Vector3(9, 10, 6)),
    ('far', Vector3(40, 10, 36)),
    ('under it', Vector3(4.5, 10, 4.5)),
  ]) {
    test('a rocket fired $name comes down on its target', () {
      final hit = flight(Rocket(world, Vector3(4, 12.2, 4), up, target));

      expect(hit, isNotNull);
      expect(hit!.x, closeTo(target.x, 1));
      expect(hit.z, closeTo(target.z, 1));
      expect(hit.y, 9.5);
    });
  }

  test('it flies straight along the barrel before it turns', () {
    final rocket = Rocket(world, Vector3(4, 12.2, 4), up, Vector3(40, 10, 36));

    for (var k = 0; k < 6; k++) {
      rocket.fly(1 / 60);
    }

    // 0.1 s, within the straight run: still straight up from where it left.
    expect(rocket.position.x, 4);
    expect(rocket.position.z, 4);
    expect(rocket.position.y, closeTo(12.2 + Rocket.speed * 0.1, 1e-9));

    for (var k = 0; k < 6; k++) {
      rocket.fly(1 / 60);
    }

    // Past it, it has started to turn toward the target.
    expect(rocket.position.x, greaterThan(4));
    expect(rocket.position.z, greaterThan(4));
  });

  test('a wall in the way stops it', () {
    for (var z = 0; z < 48; z++) {
      for (var y = 10; y < 30; y++) {
        world.setVoxel(20, y, z, 1);
      }
    }

    final hit = flight(Rocket(world, Vector3(4, 12.2, 10), up, Vector3(40, 10, 10)));

    expect(hit, isNotNull);
    expect(hit!.x, 20.5);
  });

  test('it points along its flight', () {
    final rocket = Rocket(world, Vector3(4, 12.2, 4), up, Vector3(40, 10, 4));

    for (var k = 0; k < 20; k++) {
      rocket.fly(1 / 60);
    }

    final nose = Vector3(0, 0, 1).applyQuaternion(rocket.quaternion);

    expect(nose.dot(rocket.velocity.clone().normalize()), closeTo(1, 1e-6));
  });

  test('one that passes its target without hitting anything flies on straight', () {
    // A target in the air, over the ground: nothing there to hit.
    final rocket = Rocket(world, Vector3(4, 12.2, 4), up, Vector3(30, 20, 4));

    for (var k = 0; k < 120 && rocket.homing; k++) {
      expect(rocket.fly(1 / 60), isNull);
    }

    expect(rocket.homing, isFalse);

    final heading = rocket.velocity.clone();
    final distance = rocket.position.distanceTo(rocket.target);

    for (var k = 0; k < 20; k++) {
      rocket.fly(1 / 60);
    }

    // Straight on, away from the target: no turning back to it.
    expect(rocket.velocity.angleTo(heading), lessThan(1e-9));
    expect(rocket.position.distanceTo(rocket.target), greaterThan(distance + 6));
  });

  test('one that can find nothing to hit runs out of fuel', () {
    final rocket = Rocket(world, Vector3(4, 12.2, 4), up, Vector3(4, 200, 4));

    for (var k = 0; k < 600 && !rocket.lost; k++) {
      expect(rocket.fly(1 / 60), isNull);
    }

    expect(rocket.lost, isTrue);
  });
}
