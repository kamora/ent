import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ent/ent.dart';
import 'package:ent_particles/ent_particles.dart';
import 'package:test/test.dart';

final camera = PerspectiveCamera(60, 1, 0.1, 100)..position.set(0, 0, 10);

/// Runs [system] for [seconds] in frames of 1/60 s.
void run(ParticleSystem system, double seconds) {
  for (var t = 0.0; t < seconds - 1e-9; t += 1 / 60) {
    system.update(1 / 60, camera);
  }
}

void main() {
  setUpAll(() => camera.updateMatrixWorld(true));

  group('values', () {
    test('a Bézier curve from Hermite keys holds its ends and its segments', () {
      // Unity keys (0, 0, out 2) and (1, 1, in 0): p1 = 0 + 2/3, p2 = 1.
      final curve = PiecewiseBezier([(const Bezier(0, 2 / 3, 1, 1), 0)], scale: 2);
      expect(curve.genValue(0, 0), 0);
      expect(curve.genValue(1, 0), 2);
      expect(curve.genValue(0.5, 0), closeTo(2 * (3 * 0.25 * 0.5 * 2 / 3 + 3 * 0.5 * 0.25 + 0.125), 1e-9));
      expect(curve.genValue(-1, 0), 0);
    });

    test('an interval and two curves pick by the random', () {
      expect(const IntervalValue(2, 4).genValue(0.3, 0.25), 2.5);
      final low = PiecewiseBezier([(const Bezier(0, 0, 0, 0), 0)]);
      final high = PiecewiseBezier([(const Bezier(1, 1, 1, 1), 0)]);
      expect(CurveInterval(low, high, scale: 3).genValue(0.5, 0.5), 1.5);
    });

    test('a gradient blends its color and alpha keys on their own times', () {
      final gradient = Gradient([(0, Vector3(1, 0, 0)), (1, Vector3(0, 0, 1))], [(0, 0), (0.5, 1), (1, 0)]);
      final c = gradient.genColor(Vector4(), 0.25, 0);
      expect([c.x, c.y, c.z, c.w], [0.75, 0, 0.25, 0.5]);
      final fixed = Gradient([(0, Vector3(1, 0, 0)), (0.5, Vector3(0, 1, 0))], [(0, 1)], fixed: true);
      expect(fixed.genColor(Vector4(), 0.25, 0).y, 1);
    });
  });

  group('emission', () {
    test('a rate over time emits that many a second, and particles die at their life', () {
      final system = ParticleSystem(
        material: MeshBasicMaterial(),
        emissionOverTime: const ConstantValue(30),
        startLife: const ConstantValue(0.5),
        startSpeed: const ConstantValue(0),
        seed: 1,
      );
      run(system, 0.25);
      expect(system.particles.length, closeTo(7.5, 1));
      run(system, 1);

      // Steady state: half a second's worth alive.
      expect(system.particles.length, closeTo(15, 1));
    });

    test('bursts come at their times, cycles apart, once a cycle; a system that does not loop stops', () {
      final system = ParticleSystem(
        material: MeshBasicMaterial(),
        duration: 1,
        looping: false,
        emissionOverTime: const ConstantValue(0),
        emissionBursts: [const Burst(time: 0.1, count: ConstantValue(5), cycles: 2, interval: 0.5)],
        startLife: const ConstantValue(10),
        seed: 1,
      );
      run(system, 0.05);
      expect(system.particles, isEmpty);
      run(system, 0.1);
      expect(system.particles.length, 5);
      run(system, 0.5);
      expect(system.particles.length, 10);
      run(system, 1);
      expect(system.particles.length, 10);
      expect(system.playing, isFalse);
      expect(system.alive, isTrue);
    });

    test('a looping system bursts again each cycle', () {
      final system = ParticleSystem(
        material: MeshBasicMaterial(),
        duration: 0.5,
        emissionOverTime: const ConstantValue(0),
        emissionBursts: [const Burst(count: ConstantValue(1))],
        startLife: const ConstantValue(10),
        seed: 1,
      );
      run(system, 1.6);
      expect(system.particles.length, 4);
    });
  });

  group('motion', () {
    test('particles leave a sphere outward at their start speed and fall by gravity', () {
      final system = ParticleSystem(
        material: MeshBasicMaterial(),
        emissionOverTime: const ConstantValue(0),
        emissionBursts: [const Burst(count: ConstantValue(20))],
        shape: SphereEmitter(radius: 1, thickness: 0),
        startSpeed: const ConstantValue(2),
        startLife: const ConstantValue(10),
        seed: 3,
      );
      run(system, 1 / 60);
      for (final p in system.particles) {
        expect(p.position.length(), closeTo(1 + 2 / 60, 1e-6));
        expect(p.velocity.clone().normalize().dot(p.position.clone().normalize()), closeTo(1, 1e-6));
      }

      final falling = ParticleSystem(
        material: MeshBasicMaterial(),
        emissionOverTime: const ConstantValue(0),
        emissionBursts: [const Burst(count: ConstantValue(1))],
        startSpeed: const ConstantValue(0),
        startLife: const ConstantValue(10),
        gravity: const ConstantValue(1),
      )..gravityVector.set(0, -12, 0);
      run(falling, 1);

      // Explicit Euler at 60 Hz: v after n frames is 12 n / 60, and y the sum of each frame's v / 60.
      expect(falling.particles.single.velocity.y, closeTo(-12, 0.25));
      expect(falling.particles.single.position.y, closeTo(-6, 0.25));
    });

    test('a scaled system takes gravity in its own space, so the world sees the same fall', () {
      final system = ParticleSystem(
        material: MeshBasicMaterial(),
        emissionOverTime: const ConstantValue(0),
        emissionBursts: [const Burst(count: ConstantValue(1))],
        startSpeed: const ConstantValue(0),
        startLife: const ConstantValue(10),
        gravity: const ConstantValue(1),
      )..scale.set(0.5, 0.5, 0.5);
      run(system, 1);
      expect(system.particles.single.velocity.y * 0.5, closeTo(-9.81, 0.25));
    });

    test('orbital velocity turns particles about the centre and keeps their distance', () {
      final system = ParticleSystem(
        material: MeshBasicMaterial(),
        emissionOverTime: const ConstantValue(0),
        emissionBursts: [const Burst(count: ConstantValue(1))],
        shape: EdgeEmitter(radius: 0)..position.set(1, 0, 0),
        startSpeed: const ConstantValue(0),
        startLife: const ConstantValue(10),
        behaviors: [
          VelocityOverLife(
            const ConstantValue(0),
            const ConstantValue(0),
            const ConstantValue(0),
            orbital: const [ConstantValue(0), ConstantValue(0), ConstantValue(math.pi)],
          ),
        ],
      );
      run(system, 0.5 + 1 / 60);
      final p = system.particles.single.position;
      expect(p.length(), closeTo(1, 1e-6));
      expect(p.y, closeTo(1, 0.01), reason: 'a quarter turn counter-clockwise in half a second');
    });

    test('a limit with dampen slows the speed toward it frame by frame', () {
      final system = ParticleSystem(
        material: MeshBasicMaterial(),
        emissionOverTime: const ConstantValue(0),
        emissionBursts: [const Burst(count: ConstantValue(1))],
        startSpeed: const ConstantValue(10),
        startLife: const ConstantValue(10),
        behaviors: [LimitSpeedOverLife(const ConstantValue(0), dampen: 0.05)],
      );
      run(system, 1 / 60);
      expect(system.particles.single.velocity.length(), closeTo(9.5, 1e-6));
      run(system, 1);
      expect(system.particles.single.velocity.length(), closeTo(10 * math.pow(0.95, 61), 1e-3));
    });

    test('a world-space system leaves its particles where they started; a local one carries them', () {
      ParticleSystem make(bool world) => ParticleSystem(
        material: MeshBasicMaterial(),
        worldSpace: world,
        emissionOverTime: const ConstantValue(0),
        emissionBursts: [const Burst(count: ConstantValue(1))],
        startSpeed: const ConstantValue(0),
        startLife: const ConstantValue(10),
      );
      final world = make(true);
      final local = make(false);
      run(world, 1 / 60);
      run(local, 1 / 60);
      world.position.x = 3;
      local.position.x = 3;
      run(world, 1 / 60);
      run(local, 1 / 60);
      expect(world.particles.single.position.x, 0);
      expect(local.particles.single.position.clone().applyMatrix4(local.matrixWorld).x, 3);
    });
  });

  group('drawing', () {
    test('each particle draws with its color and alpha, and its billboard faces the camera', () {
      final system = ParticleSystem(
        material: MeshBasicMaterial(),
        emissionOverTime: const ConstantValue(0),
        emissionBursts: [const Burst(count: ConstantValue(3))],
        startSpeed: const ConstantValue(0),
        startLife: const ConstantValue(1),
        startSize: const ConstantValue(2),
        startColor: ConstantColor(Vector4(1, 0.5, 0.25, 1)),
        behaviors: [
          ColorOverLife(Gradient([(0, Vector3(1, 1, 1))], [(0, 1), (1, 0)])),
        ],
      );
      final turned = PerspectiveCamera(60, 1, 0.1, 100)
        ..position.set(10, 0, 0)
        ..lookAt(Vector3());
      turned.updateMatrixWorld(true);
      for (var t = 0.0; t < 0.5; t += 1 / 60) {
        system.update(1 / 60, turned);
      }

      expect(system.mesh.count, 3);
      final colors = system.mesh.instanceColor!.array as Float32List;
      expect(system.mesh.instanceColor!.itemSize, 4);
      expect(colors.sublist(0, 3), [1, 0.5, 0.25]);
      expect(colors[3], closeTo(0.5, 0.02));

      // The square's normal (+z) points at the camera, along +x; its size is 2.
      final m = Matrix4()..fromArray(system.mesh.instanceMatrix.array, 0);
      final normal = Vector3(0, 0, 1).transformDirection(m);
      expect(normal.x, closeTo(1, 1e-6));
      expect(Vector3().setFromMatrixScale(m).x, closeTo(2, 1e-6));
    });

    test('a locally aligned billboard faces the system’s way, whichever way the camera looks', () {
      final system = ParticleSystem(
        material: MeshBasicMaterial(),
        alignment: Alignment.local,
        emissionOverTime: const ConstantValue(0),
        emissionBursts: [const Burst(count: ConstantValue(1))],
        startLife: const ConstantValue(1),
      )..rotation.y = math.pi / 2;
      final turned = PerspectiveCamera(60, 1, 0.1, 100)
        ..position.set(0, 10, 0)
        ..lookAt(Vector3());
      turned.updateMatrixWorld(true);
      system.update(1 / 60, turned);
      final m = Matrix4()..fromArray(system.mesh.instanceMatrix.array, 0);

      // In the system's space the square keeps facing +z; the system's own turn takes it to face +x in the world.
      expect(Vector3(0, 0, 1).transformDirection(m).z, closeTo(1, 1e-6));
      final world = Vector3(0, 0, 1).transformDirection(m).transformDirection(system.matrixWorld);
      expect(world.x, closeTo(1, 1e-6));
    });

    test('a texture sheet frame runs left to right and top to bottom', () {
      final system =
          ParticleSystem(
              material: MeshBasicMaterial(),
              emissionOverTime: const ConstantValue(0),
              emissionBursts: [const Burst(count: ConstantValue(1))],
              startLife: const ConstantValue(1),
              behaviors: [FrameOverLife(const ConstantValue(3))],
            )
            ..tilesX = 2
            ..tilesY = 2;
      run(system, 1 / 60);

      // Frame 3 of a 2 × 2 sheet: the right column of the bottom row.
      expect((system.mesh.instanceUv!.array as Float32List).sublist(0, 4), [0.5, 0, 0.5, 0.5]);
    });
  });
}
