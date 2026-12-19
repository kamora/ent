/// How much a renderer draws, from everything the scene asks ([high]) to cheaper frames for weak GPUs.
enum Quality {
  /// Everything as the scene, its materials and the renderer's settings ask.
  high,

  /// A pixel ratio of at most 1, and MeshStandardMaterial and MeshPhysicalMaterial drawn as MeshLambertMaterial:
  /// their color, maps, emissive and transparency are kept; their shine, environment lighting and transmission are
  /// not. The registry needs the lambert variants (`"quality": true` adds them).
  medium,

  /// As [medium], without shadows.
  low,
}
