import 'dart:math' as math;

import 'package:ent_flutter/ent_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxels/character.dart';

void main() {
  late VoxelWorld world;
  late Character character;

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

    character = Character(world, 32)..place(4.5, 4.5);
  });

  /// Steps for [seconds] at 60 frames a second.
  void run(double seconds, Vector2 direction, {bool jump = false}) {
    for (var k = 0; k < (seconds * 60).round(); k++) {
      character.step(1 / 60, direction, jump);
    }
  }

  test('it stands on the top of the ground', () {
    run(0.5, Vector2(0, 0));

    expect(character.position.y, 10);
    expect(character.grounded, isTrue);
  });

  test('it walks at its speed', () {
    run(1, Vector2(1, 0));

    expect(character.position.x, closeTo(4.5 + Character.speed, 0.01));
    expect(character.position.y, 10);
  });

  test('a block one higher stops it', () {
    for (var z = 0; z < 32; z++) {
      world.setVoxel(8, 10, z, 1);
    }

    run(1.5, Vector2(1, 0));

    expect(character.position.x, inInclusiveRange(7.5, 8 - Character.radius));
    expect(character.position.y, 10);
  });

  test('it jumps onto a block one higher', () {
    for (var x = 8; x < 32; x++) {
      for (var z = 0; z < 32; z++) {
        world.setVoxel(x, 10, z, 1);
      }
    }

    run(1, Vector2(1, 0));
    expect(character.position.x, inInclusiveRange(7.5, 8 - Character.radius));

    run(0.1, Vector2(1, 0), jump: true);
    run(1, Vector2(1, 0));
    expect(character.position.x, greaterThan(9));
    expect(character.position.y, 11);
  });

  test('a wall of two voxels stops it', () {
    for (var z = 0; z < 32; z++) {
      world
        ..setVoxel(8, 10, z, 1)
        ..setVoxel(8, 11, z, 1);
    }

    run(2, Vector2(1, 0));

    expect(character.position.x, lessThan(8 - Character.radius + 0.01));
    expect(character.position.y, 10);
  });

  test('it jumps and lands again', () {
    character.step(1 / 60, Vector2(0, 0), true);

    expect(character.grounded, isFalse);
    expect(character.position.y, greaterThan(10));

    run(1, Vector2(0, 0));

    expect(character.position.y, 10);
    expect(character.grounded, isTrue);
  });

  test('it falls into a hole down to what is left', () {
    for (var x = 2; x < 8; x++) {
      for (var z = 2; z < 8; z++) {
        for (var y = 3; y < 10; y++) {
          world.setVoxel(x, y, z, 0);
        }
      }
    }

    run(1, Vector2(0, 0));

    expect(character.position.y, 3);
    expect(character.grounded, isTrue);
  });

  test('the launcher stands on the middle of its back, above its head, and points up', () {
    // Facing +z, its back is toward -z; facing +x, toward -x.
    expect(character.muzzle().toArray(), [closeTo(4.5, 1e-9), closeTo(12.2, 1e-9), closeTo(4.15, 1e-9)]);

    character.body.rotation.y = math.pi / 2;
    expect(character.muzzle().toArray(), [closeTo(4.15, 1e-9), closeTo(12.2, 1e-9), closeTo(4.5, 1e-9)]);
    expect(character.barrel.toArray(), [0, 1, 0]);
  });

  // A hole down to [floor] under its feet, which it falls into from standing on the top at 10.
  void hole(int floor) {
    for (var x = 2; x < 8; x++) {
      for (var z = 2; z < 8; z++) {
        for (var y = floor; y < 10; y++) {
          world.setVoxel(x, y, z, 0);
        }
      }
    }
  }

  test('a fall of 3 voxels does not hurt it', () {
    hole(7);
    run(1, Vector2(0, 0));

    expect(character.position.y, 7);
    expect(character.health.value, Character.fullHealth);
  });

  test('a longer fall hurts it, the more the longer', () {
    hole(4);
    run(1, Vector2(0, 0));

    expect(character.position.y, 4);
    expect(character.health.value, closeTo(Character.fullHealth - 30, 1e-6));
  });

  test('a fall into water does not hurt it', () {
    // The hole from the longer fall above, flooded: its floor at 4, the surface at 5.
    character = Character(world, 32, sea: 5)..place(4.5, 4.5);
    hole(4);
    run(1, Vector2(0, 0));

    expect(character.position.y, 4);
    expect(character.health.value, Character.fullHealth);
  });

  test('a fall of 13 voxels or more is lethal', () {
    for (var y = 10; y < 14; y++) {
      for (var x = 0; x < 32; x++) {
        for (var z = 0; z < 32; z++) {
          world.setVoxel(x, y, z, 1);
        }
      }
    }

    character.place(4.5, 4.5);

    for (var x = 2; x < 8; x++) {
      for (var z = 2; z < 8; z++) {
        for (var y = 1; y < 14; y++) {
          world.setVoxel(x, y, z, 0);
        }
      }
    }

    run(2, Vector2(0, 0));

    expect(character.position.y, 1);
    expect(character.dead, isTrue);
  });

  test('fall damage grows in a straight line past 3 voxels', () {
    expect(Character.fallDamage(2), 0);
    expect(Character.fallDamage(3), 0);
    expect(Character.fallDamage(4), 10);
    expect(Character.fallDamage(8), 50);
    expect(Character.fallDamage(13), Character.fullHealth);
  });

  test('blast damage falls off in a straight line to none at 10 voxels', () {
    expect(Character.blastDamage(0), 60);
    expect(Character.blastDamage(5), 30);
    expect(Character.blastDamage(10), 0);
    expect(Character.blastDamage(14), 0);
  });

  test('it tells how much health it lost, never more than it had', () {
    final losses = <double>[];
    character.onHurt = losses.add;

    character
      ..hurt(30)
      ..hurt(0)
      ..hurt(90)
      ..hurt(10);

    expect(losses, [30, 70]);
  });

  test('its health stops at 0', () {
    character.hurt(70);
    expect(character.dead, isFalse);

    character.hurt(70);
    expect(character.health.value, 0);
    expect(character.dead, isTrue);
  });

  test('in the water, it starts to drown after 3 seconds, losing 5% of its health a second', () {
    // The surface half a voxel above the ground it stands on.
    character = Character(world, 32, sea: 10.5)..place(4.5, 4.5);

    run(3, Vector2(0, 0));
    expect(character.health.value, Character.fullHealth);

    run(2, Vector2(0, 0));
    expect(character.health.value, closeTo(Character.fullHealth - 10, 0.2));
  });

  test('getting out of the water starts the count again', () {
    // Water over the first 8 columns only.
    character = Character(world, 32, sea: 10.5)..place(4.5, 4.5);

    for (var x = 8; x < 32; x++) {
      for (var z = 0; z < 32; z++) {
        world.setVoxel(x, 10, z, 1);
      }
    }

    run(2, Vector2(0, 0));
    expect(character.wet, closeTo(2, 0.02));

    // Up onto the bank: out of the water.
    run(0.5, Vector2(1, 0));
    run(0.1, Vector2(1, 0), jump: true);
    run(0.8, Vector2(1, 0));
    expect(character.position.y, 11);
    expect(character.wet, 0);

    // Back in for between 2 and 3 s: well over 3 in all, but never 3 at a time, so no harm.
    run(1, Vector2(-1, 0));
    run(2, Vector2(0, 0));
    expect(character.position.y, 10);
    expect(character.wet, inInclusiveRange(2, 3));
    expect(character.health.value, Character.fullHealth);
  });

  test('it stays within the landscape', () {
    run(10, Vector2(-1, 0));

    expect(character.position.x, Character.radius);
  });
}
