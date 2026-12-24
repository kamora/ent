## 0.1.0-dev.1

- The first version: `ParticleSystem`s emitting from `EmitterShape`s (point, sphere, hemisphere, circle, cone, box,
  edge, rectangle, donut) over time, by distance and in `Burst`s, with start values from `ValueGenerator`s
  (`ConstantValue`, `IntervalValue`, `PiecewiseBezier`, `CurveInterval`) and `ColorGenerator`s (`ConstantColor`,
  `ColorRange`, `Gradient`, `RandomColorBetweenGradient`, `RandomColor`), moved by gravity and `Behavior`s
  (`ColorOverLife`, `SizeOverLife`, `RotationOverLife`, `VelocityOverLife` with orbits, `LimitSpeedOverLife`,
  `Noise`, `FrameOverLife`, `RotationBySpeed`), in local or world space.
- Drawn as billboards, upright or flat billboards, or meshes, through one `InstancedMesh` per system, with each
  particle's color and alpha and its texture sheet frame; this needs `ent`'s four-component `instanceColor` and its
  `instanceUv`, which come after `ent` 0.1.0.
- `ParticleEffect`: a group of systems read from JSON, as a converter writes it from Unity's particle systems.
