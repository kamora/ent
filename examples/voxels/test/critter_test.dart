import 'dart:math' as math;

import 'package:ent_flutter/ent_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxels/critter.dart';

void main() {
  late VoxelWorld world;

  // Ground 10 voxels deep over 32 by 32 columns; the top of it is at 10.
  setUp(() {
    world = VoxelWorld(palette: const [0, 0x808080]);

    for (var x = 0; x < 32; x++) {
      for (var z = 0; z < 32; z++) {
        for (var y = 0; y < 10; y++) {
          world.setVoxel(x, y, z, 1);
        }
      }
    }
  });

  /// Fills the columns from [x] on (and up to [to]) with ground up to [top], or digs them down to it.
  void ground(int x, int top, {int to = 32}) {
    for (var i = x; i < to; i++) {
      for (var z = 0; z < 32; z++) {
        for (var y = 0; y < 12; y++) {
          world.setVoxel(i, y, z, y < top ? 1 : 0);
        }
      }
    }
  }

  /// Steps [critter] for [seconds] at 60 frames a second, calling [check] after each.
  void run(Critter critter, double seconds, [void Function()? check]) {
    for (var k = 0; k < (seconds * 60).round(); k++) {
      critter.step(1 / 60);
      check?.call();
    }
  }

  test('it rests, then wanders off on its own', () {
    final critter = Critter(world, 32, math.Random(1))..place(16.5, 16.5);
    var far = 0.0;

    run(critter, 30, () {
      far = math.max(far, critter.position.distanceTo(Vector3(16.5, 10, 16.5)));
    });

    expect(far, greaterThan(3));
    expect(critter.position.y, 10);
  });

  test('it walks at its speed', () {
    final critter = Critter(world, 32, math.Random(1))..place(4.5, 16.5);
    critter.walk(math.pi / 2, 5);

    run(critter, 1);

    expect(critter.position.x, closeTo(4.5 + Critter.speed, 0.01));
    expect(critter.position.z, closeTo(16.5, 0.01));
  });

  test('it hops onto a block one higher', () {
    ground(6, 11);
    final critter = Critter(world, 32, math.Random(1))..place(4.5, 16.5);
    critter.walk(math.pi / 2, 5);

    run(critter, 2);

    expect(critter.position.x, greaterThan(7));
    expect(critter.position.y, 11);
  });

  test('a wall two high turns it away', () {
    ground(6, 12);
    final critter = Critter(world, 32, math.Random(1))..place(4.5, 16.5);
    critter.walk(math.pi / 2, 5);

    run(critter, 3, () {
      expect(critter.position.x, lessThan(6));
    });

    expect(critter.heading, isNot(math.pi / 2));
    expect(critter.position.y, 10);
  });

  test('it turns back from the water', () {
    ground(16, 3);
    final critter = Critter(world, 32, math.Random(1), sea: 5)..place(12.5, 16.5);
    critter.walk(math.pi / 2, 5);

    run(critter, 3, () {
      expect(critter.position.x, lessThan(16));
    });

    expect(critter.position.y, 10);
  });

  test('wandering a long while, it never steps into the water, nor leaves the world', () {
    ground(20, 3);
    ground(0, 3, to: 6);

    for (var seed = 0; seed < 8; seed++) {
      final critter = Critter(world, 32, math.Random(seed), sea: 5)..place(12.5, 16.5);

      run(critter, 120, () {
        expect(critter.position.y, 10, reason: 'seed $seed at ${critter.position}');
        expect(critter.position.z, inInclusiveRange(Critter.radius, 32 - Critter.radius));
      });
    }
  });

  test('in the water, it walks on and hops out onto a shore one higher', () {
    ground(16, 9);
    final critter = Critter(world, 32, math.Random(1), sea: 9.5)..place(20.5, 16.5);
    critter.walk(-math.pi / 2, 5);

    run(critter, 4);

    expect(critter.position.x, lessThan(16));
    expect(critter.position.y, 10);
  });

  test('a blast nearby throws it up and away', () {
    final critter = Critter(world, 32, math.Random(1))..place(16.5, 16.5);
    critter.blast(Vector3(13.5, 10.5, 16.5));

    run(critter, 0.2);

    expect(critter.position.y, greaterThan(10.5));
    expect(critter.position.x, greaterThan(17));
  });

  test('after a blast, it runs away from it, faster than it walks', () {
    final critter = Critter(world, 32, math.Random(1))..place(10.5, 16.5);
    critter.blast(Vector3(7.5, 10.5, 16.5));

    // Its first second carries the throw; the next is its own running.
    run(critter, 1);
    final x = critter.position.x;

    run(critter, 1);

    expect(critter.position.x - x, closeTo(Critter.run, 0.01));
    expect(critter.position.z, closeTo(16.5, 0.01));
    expect(critter.position.y, 10);
  });

  test('a nearer blast throws it farther', () {
    double height(double distance) {
      final critter = Critter(world, 32, math.Random(1))..place(16.5, 16.5);
      critter.blast(Vector3(16.5 - distance, 10.5, 16.5));
      var top = 0.0;

      run(critter, 1, () {
        top = math.max(top, critter.position.y);
      });

      return top;
    }

    expect(height(2), greaterThan(height(6)));
    expect(height(6), greaterThan(10));
  });

  test('a blast out of reach does nothing to it', () {
    final critter = Critter(world, 32, math.Random(1))..place(16.5, 16.5);
    critter.blast(Vector3(16.5 - Critter.reach - 0.1, 10.5, 16.5));

    run(critter, 0.5);

    expect([critter.position.x, critter.position.y, critter.position.z], [16.5, 10, 16.5]);
    expect(critter.walking, isFalse);
  });

  test('once its fright is over, it rests and then walks at its own pace', () {
    final critter = Critter(world, 32, math.Random(1))..place(16.5, 16.5);
    critter.blast(Vector3(13.5, 10.5, 16.5));

    run(critter, Critter.fright + 0.1);

    expect(critter.walking, isFalse);

    critter.walk(-math.pi / 2, 5);
    final x = critter.position.x;

    run(critter, 1);

    expect(critter.position.x, closeTo(x - Critter.speed, 0.01));
  });
}
