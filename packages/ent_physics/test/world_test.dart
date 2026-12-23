import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ent/ent.dart';
import 'package:ent_physics/ent_physics.dart';
import 'package:test/test.dart';

const ball = PhysicsMaterial(bounce: 1, friction: 0);

/// A floor whose top is at y = 0, turned by [angle] about z.
MeshCollider floor({PhysicsMaterial material = PhysicsMaterial.standard, double angle = 0}) {
  final mesh = Mesh(BoxGeometry(40, 1, 40))
    ..position.set(0.5 * math.sin(angle), -0.5 * math.cos(angle), 0)
    ..rotation.z = angle;
  return MeshCollider.fromMesh(mesh, material: material);
}

/// A world with Falling Soul's gravity and one body of radius 0.4 at height [y].
(PhysicsWorld, SphereBody) drop(Collider ground, double y, {PhysicsMaterial material = ball}) {
  final body = SphereBody(0.4, material: material)..position.y = y;
  final world = PhysicsWorld()
    ..gravity.set(0, -12, 0)
    ..colliders.add(ground)
    ..bodies.add(body);
  return (world, body);
}

void run(PhysicsWorld world, int steps) {
  for (var i = 0; i < steps; i++) {
    world.step(0.02);
  }
}

void main() {
  test('box faces point outwards', () {
    final v = BoxCollider(Vector3(2, 4, 6)).triangles;
    for (var i = 0; i < v.length; i += 9) {
      final a = Vector3(v[i + 3] - v[i], v[i + 4] - v[i + 1], v[i + 5] - v[i + 2]);
      final b = Vector3(v[i + 6] - v[i], v[i + 7] - v[i + 1], v[i + 8] - v[i + 2]);
      final centre = Vector3(
        v[i] + v[i + 3] + v[i + 6],
        v[i + 1] + v[i + 4] + v[i + 7],
        v[i + 2] + v[i + 5] + v[i + 8],
      );
      expect(Vector3().crossVectors(a, b).dot(centre), greaterThan(0), reason: 'triangle ${i ~/ 9}');
    }
  });

  test('fromMesh takes the mesh through its world matrix', () {
    final parent = Group()..position.set(0, 5, 0);
    final mesh = Mesh(BoxGeometry(2, 2, 2))..position.set(1, 0, 0);
    parent.add(mesh);
    final v = MeshCollider.fromMesh(mesh).triangles;
    final xs = [for (var i = 0; i < v.length; i += 3) v[i]];
    final ys = [for (var i = 1; i < v.length; i += 3) v[i]];
    expect(xs.reduce(math.min), closeTo(0, 1e-9));
    expect(xs.reduce(math.max), closeTo(2, 1e-9));
    expect(ys.reduce(math.min), closeTo(4, 1e-9));
    expect(ys.reduce(math.max), closeTo(6, 1e-9));
  });

  test('fromMesh takes a matrix set by hand', () {
    final mesh = Mesh(BoxGeometry(2, 2, 2))
      ..matrixAutoUpdate = false
      ..matrix.makeTranslation(10, 0, 0);
    final v = MeshCollider.fromMesh(mesh).triangles;
    final xs = [for (var i = 0; i < v.length; i += 3) v[i]];
    expect(xs.reduce(math.min), closeTo(9, 1e-9));
    expect(xs.reduce(math.max), closeTo(11, 1e-9));
  });

  test('a body without bounce comes to rest on the floor', () {
    final (world, body) = drop(floor(), 2, material: PhysicsMaterial.standard);
    run(world, 200);
    expect(body.position.y, closeTo(0.4, 0.02));
    expect(body.velocity.y.abs(), lessThan(1e-6));
  });

  test('a bouncing material bounces at the average of its bounce and the floor one', () {
    final (world, body) = drop(floor(), 3);
    for (var i = 0; i < 100; i++) {
      final before = body.velocity.y - 12 * 0.02;
      world.step(0.02);
      if (body.velocity.y > 0) {
        expect(before, lessThan(-2));
        expect(body.velocity.y / -before, closeTo(0.5, 0.01));
        return;
      }
    }

    fail('it never bounced');
  });

  test('contacts closing slower than the threshold do not bounce', () {
    final (world, body) = drop(floor(), 0.45);
    for (var i = 0; i < 20; i++) {
      world.step(0.02);
      expect(body.velocity.y, lessThanOrEqualTo(1e-9));
    }
  });

  test('the minimum combine takes the lower bounce: nothing bounces off a surface without bounce', () {
    const rail = PhysicsMaterial(bounce: 0, friction: 0.6, bounceCombine: PhysicsCombine.minimum);
    final (world, body) = drop(floor(material: rail), 3);
    for (var i = 0; i < 100; i++) {
      world.step(0.02);
      expect(body.velocity.y, lessThan(0.5));
    }
  });

  test('on a slope with friction a body rolls without slipping', () {
    const angle = 0.35;
    final (world, body) = drop(floor(angle: angle), 0);
    body.position.set(-0.4 * math.sin(angle), 0.4 * math.cos(angle), 0);
    run(world, 50);

    // Down the slope, to the left, at 5/7 g sin a, turning counter-clockwise with its contact point at rest.
    expect(body.velocity.length(), closeTo(5 / 7 * 12 * math.sin(angle), 0.15));
    expect(
      body.velocity.x * math.cos(angle) + body.velocity.y * math.sin(angle) + 0.4 * body.angularVelocity.z,
      closeTo(0, 0.02),
    );
    expect(body.angularVelocity.z, greaterThan(0));
  });

  test('a body rolls down a slope turned in 3D, along its fall line', () {
    final mesh = Mesh(BoxGeometry(40, 1, 40))
      ..rotation.set(0.3, 0, 0)
      ..position.set(0, -0.5, 0);
    final (world, body) = drop(MeshCollider.fromMesh(mesh), 0.5);
    run(world, 100);

    // Tilted about x, the floor falls toward +z.
    expect(body.velocity.z, greaterThan(1));
    expect(body.velocity.x.abs(), lessThan(1e-6));
    expect(body.angularVelocity.x, greaterThan(0));
  });

  test('a body frozen along z stays in its plane, pushed only across it', () {
    final mesh = Mesh(BoxGeometry(40, 1, 40))
      ..rotation.set(0.3, 0, 0.3)
      ..position.set(0, -0.5, 0);
    final (world, body) = drop(MeshCollider.fromMesh(mesh), 0.5);
    body
      ..freezePosition = {Axis.z}
      ..freezeRotation = {Axis.x, Axis.y};
    run(world, 100);
    expect(body.position.z, 0);
    expect(body.velocity.x, lessThan(-1));
    expect(body.angularVelocity.x, 0);
    expect(body.angularVelocity.y, 0);
  });

  // A thin rod's far side once pulled the ball through it: one-sided triangles leave only the near side to touch.
  test('a body comes to rest on two thin rods, not between or through them', () {
    final rods = [
      for (final z in [-0.3, 0.3])
        MeshCollider.fromMesh(
          Mesh(CylinderGeometry(0.03, 0.03, 4, 8))
            ..rotation.z = math.pi / 2
            ..position.set(0, 0, z),
        ),
    ];
    final body = SphereBody(0.4)
      ..position.y = 1
      ..freezePosition = {Axis.z, Axis.x};
    final world = PhysicsWorld()
      ..gravity.set(0, -12, 0)
      ..colliders.addAll(rods)
      ..bodies.add(body);
    run(world, 150);

    // Its centre rests where it touches both rods, 0.43 from each rod's axis.
    expect(body.position.y, closeTo(math.sqrt(0.43 * 0.43 - 0.09), 0.02));
    expect(body.velocity.y.abs(), lessThan(1e-3));
  });

  test('a trigger reports a body entering once', () {
    final zone = BoxCollider(Vector3(10, 1, 1), trigger: true)..position.y = -2;
    final body = SphereBody(0.4);
    final entered = <Collider>[];
    final world = PhysicsWorld()
      ..gravity.set(0, -12, 0)
      ..colliders.add(zone)
      ..bodies.add(body)
      ..onTrigger = (_, collider) => entered.add(collider);
    run(world, 60);
    expect(entered, [zone]);
  });

  test('contacts report the body and the collider it started touching, once', () {
    final ground = floor(material: PhysicsMaterial.standard);
    final (world, body) = drop(ground, 1, material: PhysicsMaterial.standard);
    final touched = <(SphereBody, Collider)>[];
    world.onContact = (b, c) => touched.add((b, c));
    run(world, 100);
    expect(touched, [(body, ground)]);
  });

  test('bodies move independently and pass through each other', () {
    final ground = floor(material: PhysicsMaterial.standard);
    final a = SphereBody(0.4)..position.set(0, 1, 0);
    final b = SphereBody(0.4)..position.set(0, 2, 0);
    final world = PhysicsWorld()
      ..gravity.set(0, -12, 0)
      ..colliders.add(ground)
      ..bodies.addAll([a, b]);
    run(world, 200);
    expect(a.position.y, closeTo(0.4, 0.02));
    expect(b.position.y, closeTo(0.4, 0.02));
  });

  test('the world moves the object of each body', () {
    final object = Mesh();
    final (world, body) = drop(floor(), 2);
    body.object = object;
    run(world, 10);
    expect(object.position.equals(body.position), isTrue);
  });

  test('attached to a game, the world steps at its fixed rate', () {
    final game = Game(Scene());
    final world = PhysicsWorld();
    final body = SphereBody(0.4);
    world.bodies.add(body);
    world.attach(game);
    game.update(0.1);

    // Five steps of 0.02 under gravity: each adds 0.1962 to the speed before moving.
    expect(body.velocity.y, closeTo(-9.81 * 0.1, 1e-9));
    expect(body.position.y, closeTo(-9.81 * 0.02 * 0.02 * (1 + 2 + 3 + 4 + 5), 1e-9));
  });

  test('collider bounds are checked before triangles', () {
    final far = MeshCollider(Float64List.fromList([0, 0, 0, 1, 0, 0, 0, 1, 0]))..position.x = 100;
    final (world, body) = drop(far, 0.2);
    run(world, 10);
    expect(body.velocity.y, closeTo(-12 * 0.2, 1e-9));
  });
}
