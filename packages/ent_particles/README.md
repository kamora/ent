# ent_particles

Particle systems for [Ent Engine][ent], modelled on [three.quarks][quarks] and played as Unity's particle systems
play, so effects made in Unity look the same here. Pure Dart, on [`ent`][ent] alone.

- `ParticleSystem`: an `Object3D` that emits from its `shape` over `duration` seconds, at `emissionOverTime` a
  second, by `emissionOverDistance` and in `emissionBursts`; each particle starts with `startLife`, `startSpeed`,
  `startSize`, `startRotation` and `startColor`, falls by `gravity`, and is moved by the system's `behaviors`. Call
  `update(dt, camera)` each frame; it draws through its child `mesh`, an `InstancedMesh`, as billboards or meshes.
- Values: `ConstantValue`, `IntervalValue`, `PiecewiseBezier` (Unity's curves are cubic Bézier segments exactly) and
  `CurveInterval`; colors: `ConstantColor`, `ColorRange`, `Gradient`, `RandomColorBetweenGradient`, `RandomColor`.
- Shapes: `PointEmitter`, `SphereEmitter`, `HemisphereEmitter`, `CircleEmitter`, `ConeEmitter`, `BoxEmitter`,
  `EdgeEmitter`, `RectangleEmitter`, `DonutEmitter`, each with its own place, `randomDirection` and
  `sphericalDirection`.
- Behaviours: `ColorOverLife`, `SizeOverLife`, `RotationOverLife`, `VelocityOverLife` (with orbits and a radial
  speed), `LimitSpeedOverLife`, `Noise`, `FrameOverLife`, `RotationBySpeed`.
- `ParticleEffect`: systems played together, read from JSON with `load` or, its textures and meshes at hand,
  `fromJson`.

```dart
final sparks = ParticleSystem(
  material: MeshBasicMaterial({'map': spark, 'transparent': true, 'blending': AdditiveBlending, 'depthWrite': false}),
  duration: 1,
  shape: SphereEmitter(radius: 0.5),
  emissionOverTime: const ConstantValue(50),
  startLife: const IntervalValue(0.3, 0.4),
  startSpeed: const ConstantValue(0),
  startSize: const IntervalValue(0.05, 0.2),
  behaviors: [ColorOverLife(Gradient([(0, Vector3(1, 1, 1))], [(0, 1), (1, 0)]))],
);
scene.add(sparks);
game.every(1 / 60, () => sparks.update(1 / 60, camera));
```

## How it plays

It follows Unity's particle system where an effect's look depends on it:

- Start values are drawn at the system's moment in its cycle; behaviours read each particle's age in its life, with
  randoms drawn once per particle, so a range holds through a particle's life.
- Velocity over lifetime moves a particle without adding to its own velocity; limits dampen the excess once a frame
  at 60 Hz; gravity acts in world space, through a local system's turn and scale.
- Shapes are laid out as Unity's, mirrored into Ent's right-handed space: what Unity emits along +z goes along -z.
- A billboard larger than `maxScreenSize` of the view's height is drawn at that size, as Unity's renderer caps it.
- `Noise` is a smooth wander standing in for Unity's curl noise, not the same field.

Each particle's color and alpha reach the GPU through the mesh's four-component `instanceColor`, and its texture
sheet frame through `instanceUv`: both Ent extensions to `InstancedMesh`, from `ent` 0.1.1.

## Install and status

```sh
flutter pub add ent_particles
```

Version `0.1.0`, stable, for `ent` 0.2 (`ent: ^0.2.0`). Within 0.1 its public API only grows, and a change that breaks
it comes with 0.2.0. A game draws with one of Ent's renderers, such as [`ent_flutter`][ent_flutter].

Its tests:

```sh
dart test
```

[ent]: https://pub.dev/packages/ent
[quarks]: https://github.com/Alchemist0823/three.quarks
[ent_flutter]: https://pub.dev/packages/ent_flutter
