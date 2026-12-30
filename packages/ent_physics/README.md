# ent_physics

Physics for [Ent Engine][ent]: sphere bodies against static triangle meshes and boxes, stepped at a fixed rate with
PhysX's contact rules, so a game ported from Unity plays as it did there. Pure Dart, on [`ent`][ent] alone.

- `PhysicsWorld`: its `bodies`, `colliders` and `gravity`; `step(dt)`, or `attach(game)` to step every 0.02 s of a
  `Game`'s time; `onContact` and `onTrigger` report what a body started touching or entered.
- `SphereBody`: a dynamic sphere with `position`, `velocity`, `angularVelocity` and `quaternion`, constrained by
  `freezePosition` and `freezeRotation` as a Unity Rigidbody; its `object`, if set, follows it.
- `MeshCollider`, `BoxCollider`: static shapes, solid or `trigger`, moved as a whole by `position`.
  `MeshCollider.fromMesh(mesh)` takes a mesh's triangles where it stands.
- `PhysicsMaterial`: bounce, friction and how they combine, as Unity's PhysicMaterial.

```dart
final world = PhysicsWorld()..gravity.set(0, -12, 0);
final ball = SphereBody(0.4, material: const PhysicsMaterial(bounce: 1, friction: 0), object: soul)
  ..freezePosition = {Axis.z}
  ..freezeRotation = {Axis.x, Axis.y};
world
  ..bodies.add(ball)
  ..colliders.add(MeshCollider.fromMesh(pad))
  ..onContact = (body, collider) => score(collider.userData)
  ..attach(game);
```

## How it behaves

It follows PhysX 4.1, which Unity 2022 runs, where a game's feel depends on it:

- Materials combine bounce and friction by `PhysicsCombine`: average, minimum, multiply or maximum, the later mode
  winning when two materials differ.
- A contact bounces only when it closes faster than `bounceThreshold` (2 by default); slower ones come to rest. A
  bouncing contact leaves at its combined bounce times its approach speed and is not pushed out that step.
- Contacts start `contactOffset` (0.02) before touching. A body that sank in is pushed out at 0.8 of its depth per
  step, at most `maxDepenetration` (10) per second, over `iterations` (6) rounds; one more round without the push
  follows the move, so pushing out never leaves the body moving.
- Friction acts at the contact point, at 0.8 of its effective mass per round as PhysX solves it: a sphere on a slope
  rolls without slipping.
- Triangles are one-sided, as PhysX meshes are by default: nothing touches a triangle from behind, so thin parts do not
  pull a body through from their far side. A trigger needs a closed mesh, to tell inside from outside.

Bodies do not collide with each other. Only spheres move; there are no joints.

## Install and status

```sh
flutter pub add ent_physics
```

Version `0.1.0`, stable, for `ent` 0.2 (`ent: ^0.2.0`). Within 0.1 its public API only grows, and a change that breaks
it comes with 0.2.0. A game draws with one of Ent's renderers, such as [`ent_flutter`][ent_flutter].

Its tests:

```sh
dart test
```

[ent]: https://github.com/kamora/ent
[ent_flutter]: https://pub.dev/packages/ent_flutter
