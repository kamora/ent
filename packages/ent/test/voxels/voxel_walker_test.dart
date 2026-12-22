import 'dart:math' as math;

import 'package:test/test.dart';
import 'package:ent/ent.dart';

// VoxelWalker is Ent's own design: checked against what it promises. It stands on the ground, walks until a voxel is
// in the way, climbs steps up to its step height, jumps, lands and falls, and keeps to its bounds.

// Ground 10 voxels deep over 32 by 32 columns; its top is at 10.
VoxelWorld ground() {
  final world = VoxelWorld(palette: const [0, 0x808080]);

  for (var x = 0; x < 32; x++) {
    for (var z = 0; z < 32; z++) {
      for (var y = 0; y < 10; y++) {
        world.setVoxel(x, y, z, 1);
      }
    }
  }

  return world;
}

// A wall across the world at x = 8, from y = 10 up to [top] (not included).
void wall(VoxelWorld world, int top) {
  for (var z = 0; z < 32; z++) {
    for (var y = 10; y < top; y++) {
      world.setVoxel(8, y, z, 1);
    }
  }
}

void main() {
  late VoxelWorld world;

  setUp(() {
    world = ground();
  });

  // A walker with [step], placed at (4.5, 4.5) on the ground at 10.
  VoxelWalker walker({int step = 0}) {
    return VoxelWalker(world, Object3D(), step: step, bounds: Box2(Vector2(0, 0), Vector2(32, 32)))
      ..place(4.5, 4.5, top: 9);
  }

  // Moves [w] for [seconds] at 60 frames a second, walking ([dx], [dz]) voxels per second.
  void run(VoxelWalker w, double seconds, double dx, double dz) {
    for (var k = 0; k < (seconds * 60).round(); k++) {
      w.move(1 / 60, dx / 60, dz / 60);
    }
  }

  test('it stands on the top of the ground and walks on it', () {
    final w = walker();
    run(w, 0.5, 0, 0);
    expect(w.object.position.y, 10);
    expect(w.grounded, isTrue);

    run(w, 1, 7, 0);
    expect(w.object.position.x, closeTo(11.5, 1e-9));
    expect(w.object.position.y, 10);
  });

  test('without a step height, a block one higher stops it', () {
    wall(world, 11);
    final w = walker();
    run(w, 2, 7, 0);

    expect(w.object.position.x, inInclusiveRange(7.5, 8 - w.radius));
    expect(w.object.position.y, 10);
  });

  test('with a step height of 1, it climbs a block one higher and walks on', () {
    for (var x = 8; x < 32; x++) {
      for (var z = 0; z < 32; z++) {
        world.setVoxel(x, 10, z, 1);
      }
    }

    final w = walker(step: 1);
    run(w, 1, 7, 0);

    expect(w.object.position.x, greaterThan(10));
    expect(w.object.position.y, 11);
    expect(w.grounded, isTrue);
  });

  test('with a step height of 1, a wall two high stops it', () {
    wall(world, 12);
    final w = walker(step: 1);
    run(w, 2, 7, 0);

    expect(w.object.position.x, inInclusiveRange(7.5, 8 - w.radius));
    expect(w.object.position.y, 10);
  });

  test('it climbs no step without the room for its head', () {
    wall(world, 11);

    // A ceiling at 12 over the walker: up the step, its head (11 to 13) would meet it.
    for (var x = 0; x < 8; x++) {
      for (var z = 0; z < 32; z++) {
        world.setVoxel(x, 12, z, 1);
      }
    }

    final w = walker(step: 1);
    run(w, 2, 7, 0);

    expect(w.object.position.x, inInclusiveRange(7.5, 8 - w.radius));
    expect(w.object.position.y, 10);
  });

  test('it jumps, but not in the air, and lands again', () {
    final w = walker();
    expect(w.jump(11), isTrue);
    w.move(1 / 60, 0, 0);
    expect(w.grounded, isFalse);
    expect(w.object.position.y, greaterThan(10));
    expect(w.jump(11), isFalse);

    run(w, 1.5, 0, 0);
    expect(w.object.position.y, 10);
    expect(w.grounded, isTrue);
  });

  test('a jump onto a block one higher', () {
    for (var x = 8; x < 32; x++) {
      for (var z = 0; z < 32; z++) {
        world.setVoxel(x, 10, z, 1);
      }
    }

    final w = walker();
    run(w, 1, 7, 0);
    w.jump(11);
    run(w, 1, 7, 0);

    expect(w.object.position.x, greaterThan(9));
    expect(w.object.position.y, 11);
  });

  test('its head stops a jump under a ceiling', () {
    // A ceiling at 12: standing, its head (10 to 12) fits under it.
    for (var x = 0; x < 32; x++) {
      for (var z = 0; z < 32; z++) {
        world.setVoxel(x, 12, z, 1);
      }
    }

    final w = walker()..jump(11);
    var top = 0.0;

    for (var k = 0; k < 60; k++) {
      w.move(1 / 60, 0, 0);
      top = math.max(top, w.object.position.y);
    }

    // Its head (y to y + 2) meets the ceiling at 12 once its feet reach 11; free, it would rise to about 11.9.
    expect(top, inInclusiveRange(10.5, 11));
    expect(w.object.position.y, 10);
  });

  test('it falls into a hole down to what is left, even in long steps', () {
    final w = walker();

    for (var x = 2; x < 8; x++) {
      for (var z = 2; z < 8; z++) {
        for (var y = 3; y < 10; y++) {
          world.setVoxel(x, y, z, 0);
        }
      }
    }

    // A tenth of a second per step: the fall ends faster than one voxel a step.
    for (var k = 0; k < 20; k++) {
      w.move(0.1, 0, 0);
    }

    expect(w.object.position.y, 3);
    expect(w.grounded, isTrue);
  });

  test('it keeps to its bounds', () {
    final w = walker();
    run(w, 10, -7, 0);

    expect(w.object.position.x, w.radius);
  });
}
