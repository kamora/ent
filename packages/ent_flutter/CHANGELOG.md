## 0.2.0

- On `ent` and `ent_renderer` 0.2.0, which it exports: a static branch shows its changes only after `refresh()`, and
  static batches follow it (their changelogs say more). Nothing of its own changes. Within 0.2 its API only grows; a
  change that breaks it comes with 0.3.0.

## 0.1.0

- The first stable version, on `ent`, `ent_impeller` and `ent_renderer` 0.1.0, compiling `ent_shaders` 0.1.0. Within
  0.1 its API only grows; a change that breaks it comes with 0.2.0.
- A conditional that is the whole value of a `return` is written as two cases, with no change in behaviour.

## 0.1.0-dev.8

- Needs `ent_renderer` 0.1.0-dev.8 and compiles `ent_shaders` 0.1.0-dev.4: exports `Quality`, the renderer's quality
  levels. A frame drawn below the screen's pixel ratio is scaled up with filtering.

## 0.1.0-dev.7

- Needs `ent_renderer` 0.1.0-dev.7, whose shadow maps share one atlas, and compiles `ent_shaders` 0.1.0-dev.3.

## 0.1.0-dev.6

- Needs `ent_renderer` 0.1.0-dev.6 and `ent` 0.1.0-dev.7, with their renamed API. `FlutterGpuRenderer.render` returns
  nothing instead of a `ui.Image`: take one with `renderer.texture!.asImage()`.

## 0.1.0-dev.5

- Needs `ent_renderer` 0.1.0-dev.5 and `ent` 0.1.0-dev.6: exports `PointerInput`, the mouse and touch for `ent`'s
  input map, and `ent`'s voxels (`VOXLoader`, `VoxelWorld`, `VoxelDebris`).

## 0.1.0-dev.4

- Needs `ent_renderer` 0.1.0-dev.4 and `ent` 0.1.0-dev.4: exports `ent`'s game layer (`Game`, tweens, `Input`) and the
  input widgets `KeyboardInput`, `Joystick` and `TouchButton`.
- The example imports `package:material_ui/material_ui.dart`, the replacement for the deprecated
  `package:flutter/material.dart`.

## 0.1.0-dev.3

- Needs `ent_renderer` 0.1.0-dev.2: warnings from the shared core start with `ENT.FlutterGpuRenderer:`.

## 0.1.0-dev.2

- **Breaking:** the app names its shader registry under `ent_flutter` (`hooks: user_defines: ent_flutter: shaders:`)
  instead of `ent_shaders`. This package's own build hook compiles the shaders, keeping only the backends Flutter GPU
  runs on the target (Metal, Vulkan), into its asset `packages/ent_flutter/build/shaderbundles/ent.shaderbundle`.
- The renderer core moved to `ent_renderer`, shared with `ent_opengl`: `FlutterGpuRenderer` extends its
  `GpuRenderer`. `EntView`, `OrbitControlsListener` and `FlutterPlatform` come from there too; `ent_flutter` still
  exports them, so apps import nothing new.
- Needs `ent_shaders` 0.1.0-dev.2.

## 0.1.0-dev.1

- First release: `FlutterGpuRenderer` on Flutter GPU, `EntView`, `OrbitControlsListener` and `FlutterPlatform`, with
  build-time shader variants named in the app's `pubspec.yaml`.
