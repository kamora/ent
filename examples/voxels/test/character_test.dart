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

  test('it climbs a step of one voxel', () {
    for (var z = 0; z < 32; z++) {
      world.setVoxel(8, 10, z, 1);
    }

    run(1.5, Vector2(1, 0));

    expect(character.position.x, greaterThan(9));
    expect(character.position.y, 10);
  });

  test('a ledge of one voxel lifts it onto it', () {
    for (var x = 8; x < 32; x++) {
      for (var z = 0; z < 32; z++) {
        world.setVoxel(x, 10, z, 1);
      }
    }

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

  test('it stays within the landscape', () {
    run(10, Vector2(-1, 0));

    expect(character.position.x, Character.radius);
  });
}
