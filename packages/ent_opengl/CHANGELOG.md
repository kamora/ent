## 0.2.0

- On `ent` and `ent_renderer` 0.2.0, which it exports: a static branch shows its changes only after `refresh()`, and
  static batches follow it (their changelogs say more). Nothing of its own changes. Within 0.2 its API only grows; a
  change that breaks it comes with 0.3.0.

## 0.1.0

- The first stable version, on `ent`, `ent_impeller` and `ent_renderer` 0.1.0 and `wrangle` 1.0.0, the same ANGLE
  build as 0.1.0-dev.1. Within 0.1 its API only grows; a change that breaks it comes with 0.2.0.
- A conditional that is the whole value of a `return` is written as two cases, with no change in behaviour.

## 0.1.0-dev.8

- Needs `ent_renderer` 0.1.0-dev.8: exports `Quality`, the renderer's quality levels. A frame drawn below the screen's
  pixel ratio is scaled up with filtering.
- The renderer no longer waits for the GPU: a submit used to call `glFinish`. Completion is reported by a fence, and
  presenting completes once the GPU has drawn the frame, on macOS and Android alike; `EntView` keeps at most two
  frames in flight. On a Galaxy A22 the voxels demo's Dart work per frame drops from about 250-300 ms to about 65 ms.

## 0.1.0-dev.7

- Needs `ent_renderer` 0.1.0-dev.7, whose shadow maps share one atlas (`ent_shaders` 0.1.0-dev.3): the lit programs
  read them through one sampler, which Mali GPUs draw much faster.

## 0.1.0-dev.6

- Needs `ent_renderer` 0.1.0-dev.6 and `ent` 0.1.0-dev.7, with their renamed API; `render` returns nothing.
- `OpenGlRenderer` is `OpenGLRenderer`. The package exports only the renderer (with all of `ent` and the widgets):
  `GlContext`, `GlLibrary`, `GlShader`, `GlSurface`, `GlTexture` and `memberOffsets` are internal.
- The Android plugin is `io.kamora.ent_opengl.EntOpenGLPlugin` (was `vn.kamora.ent_opengl.EntOpenGlPlugin`), and the
  macOS plugin class `EntOpenGLPlugin`.

## 0.1.0-dev.5

- Needs `ent_renderer` 0.1.0-dev.5 and `ent` 0.1.0-dev.6: exports `PointerInput`, the mouse and touch for `ent`'s
  input map, and `ent`'s voxels (`VOXLoader`, `VoxelWorld`, `VoxelDebris`).

## 0.1.0-dev.4

- Needs `ent_renderer` 0.1.0-dev.4 and `ent` 0.1.0-dev.4: exports `ent`'s game layer (`Game`, tweens, `Input`) and the
  input widgets `KeyboardInput`, `Joystick` and `TouchButton`.
- The example imports `package:material_ui/material_ui.dart`, the replacement for the deprecated
  `package:flutter/material.dart`; the repository's example app is now `examples/cube`.
- The Android plugin's Gradle file asks for the Android Gradle Plugin 9.1.1, which Flutter 3.50.1 requires.

## 0.1.0-dev.3

- Anisotropic filtering: `texture.anisotropy` applies up to the GPU's limit, read from
  EXT_texture_filter_anisotropic (`maxSamplerAnisotropy` was 1).

## 0.1.0-dev.2

- Needs `ent_renderer` 0.1.0-dev.2: warnings from the shared core start with `ENT.OpenGlRenderer:`, not
  `ENT.FlutterGpuRenderer:`.
- The example is the one file `example/main.dart`; the example app moved to the repository's `examples/opengl`.

## 0.1.0-dev.1

- First release: `OpenGlRenderer` on OpenGL ES 3, on ANGLE (from `wrangle`) on macOS and the system's OpenGL ES on
  Android, with `EntView` showing its frames through a platform texture. Its build hook compiles the shaders as
  GLSL ES 3.00 only; the app names its shader registry under `hooks: user_defines: ent_opengl: shaders:`.
