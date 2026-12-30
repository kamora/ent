## 0.1.0

- The first stable version: the API of 0.1.0-dev.1, unchanged, on `ent` 0.2.0. Within 0.1 its API only grows; a
  change that breaks it comes with 0.2.0.

## 0.1.0-dev.1

- The first version: `ParticleSystem`s emitting from `EmitterShape`s (point, sphere, hemisphere, circle, cone, box,
  edge, rectangle, donut) over time, by distance and in `Burst`s, with start values from `ValueGenerator`s
  (`ConstantValue`, `IntervalValue`, `PiecewiseBezier`, `CurveInterval`) and `ColorGenerator`s (`ConstantColor`,
  `ColorRange`, `Gradient`, `RandomColorBetweenGradient`, `RandomColor`), moved by gravity and `Behavior`s
  (`ColorOverLife`, `SizeOverLife`, `RotationOverLife`, `VelocityOverLife` with orbits, `LimitSpeedOverLife`,
  `Noise`, `FrameOverLife`, `RotationBySpeed`), in local or world space.
- Drawn as billboards, upright or flat billboards, or meshes, through one `InstancedMesh` per system, with each
  particle's color and alpha and its texture sheet frame; on `ent` 0.1.1 for its four-component `instanceColor`
  and its `instanceUv`, and a renderer that draws them, as `ent_renderer` 0.1.1 does.
- `ParticleEffect`: a group of systems read from JSON, as a converter writes it from Unity's particle systems.
- `Alignment`: a particle faces the camera, its system's way or the world's, as Unity's render alignment.
