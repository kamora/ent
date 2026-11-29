import 'dart:math' as math;

import 'package:ent_flutter/ent_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxels/effects.dart';

void main() {
  /// A puff of [life] seconds at the origin, standing still.
  void puff(Puffs puffs, double life) {
    puffs.emit(Vector3(), Vector3(), life: life, from: 1, to: 1, start: 0xffffff, end: 0x000000);
  }

  test('a puff lives its life and then vanishes', () {
    final puffs = Puffs(MeshBasicMaterial(), 8);

    puff(puffs, 0.5);
    puffs.update(0.4);
    expect(puffs.count, 1);

    puffs.update(0.2);
    expect(puffs.count, 0);
  });

  test('at capacity, a new puff replaces the oldest', () {
    final puffs = Puffs(MeshBasicMaterial(), 2);

    puff(puffs, 1);
    puff(puffs, 3);
    puff(puffs, 3);
    puffs.update(2);

    // Both long-lived ones are left; had the newest been dropped instead, only one would be by now.
    expect(puffs.count, 2);
  });

  test('a puff slows down with drag', () {
    final puffs = Puffs(MeshBasicMaterial(), 1, drag: 2)
      ..emit(Vector3(), Vector3(10, 0, 0), life: 20, from: 1, to: 1, start: 0, end: 0);

    for (var k = 0; k < 600; k++) {
      puffs.update(1 / 60);
    }

    // Moving at v·e^(-2t), it can never pass v/2, and after 10 s it has nearly got there (just short of it, since each
    // frame slows it before moving it).
    final matrix = Matrix4();
    puffs.getMatrixAt(0, matrix);
    expect(Vector3().setFromMatrixPosition(matrix).x, inInclusiveRange(4.85, 5));
  });

  test('blood comes in proportion to the health lost, up to a gush', () {
    final effects = Effects(random: math.Random(1))..bleed(Vector3(), 10);
    effects.update(0);
    expect(effects.blood.count, 8);

    effects.bleed(Vector3(), 500);
    effects.update(0);
    expect(effects.blood.count, 8 + Effects.gush);
  });

  test('small hurts add up to drops', () {
    final effects = Effects(random: math.Random(1));

    // Drowning's 5 a second, a frame at a time, for 70 frames: 4.67 drops owed, so 4 shed.
    for (var k = 0; k < 70; k++) {
      effects.bleed(Vector3(), 5 / 60);
    }

    effects.update(0);
    expect(effects.blood.count, 4);
  });

  test('blood falls', () {
    final effects = Effects(random: math.Random(1))..bleed(Vector3(), 10);
    final matrix = Matrix4();

    for (var k = 0; k < 30; k++) {
      effects.update(1 / 60);
    }

    // Half a second on, every drop is below where it rose to: thrown up at 3 to 7, it falls at 30.
    for (var k = 0; k < effects.blood.count; k++) {
      effects.blood.getMatrixAt(k, matrix);
      expect(Vector3().setFromMatrixPosition(matrix).y, lessThan(0.5));
    }
  });

  test('a blast shakes the camera less from afar, and shake and flash fade', () {
    final near = Effects(random: math.Random(1))..blast(Vector3(), 300, 5);
    final far = Effects(random: math.Random(1))..blast(Vector3(), 300, 60);

    expect(near.shake, greaterThan(far.shake * 2));
    expect(near.flash.intensity, greaterThan(0));

    for (var k = 0; k < 120; k++) {
      near.update(1 / 60);
    }

    expect(near.shake, lessThan(1e-3));
    expect(near.flash.intensity, lessThan(1));
  });
}
