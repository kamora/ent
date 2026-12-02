## 0.1.0-dev.7

- Needs `ent_shaders` 0.1.0-dev.3. Every shadow map is copied after the shadow pass into one shadow atlas, which the
  lit programs read through one sampler: the voxels demo draws a frame in 102 ms instead of 236 ms on a Galaxy S10
  (Mali-G76, OpenGL ES). The maps keep their own targets, so a light that does not update keeps its map. A frame holds
  at most 5 spot light maps (shadow maps no longer share their slots).

## 0.1.0-dev.6

- Needs `ent` 0.1.0-dev.7. `GpuRenderer.render` returns nothing and `draw` is gone: the last frame is `frame`, and
  `EntView` shows it.
- `Joystick` reports up as positive, as every analog source does; `keyCode` adds Insert, Home, Page Up, Delete, End,
  Page Down, Num Lock and the numeric keypad.
- `readRenderTargetPixels` errors name the renderer.

## 0.1.0-dev.5

- `PointerInput` feeds the mouse and touch over its child to an `Input`: the position as `'PointerX'` and `'PointerY'`
  in normalized device coordinates, the buttons as `'Pointer'`, `'PointerSecondary'` and `'PointerMiddle'`, each down
  while any pointer holds it.

## 0.1.0-dev.4

- Needs `ent` 0.1.0-dev.4. The Flutter side of `ent`'s input map: `KeyboardInput` feeds keys (by their W3C
  `KeyboardEvent.code`) and gamepad buttons delivered as key events to an `Input` while it has focus, releasing them
  when it loses it; `Joystick`, an on-screen stick reporting two analog sources; `TouchButton`, a source held while
  touched; `keyCode` maps a Flutter physical key to its source name.

## 0.1.0-dev.3

- Internal: conditional expressions test one condition each; behaviour and frames unchanged.

## 0.1.0-dev.2

- The core's warnings name the renderer that prints them (`ENT.OpenGlRenderer: …`, `ENT.FlutterGpuRenderer: …`)
  through the new `GpuRenderer.name`, which each renderer overrides; the default is `GpuRenderer`. The blend
  equation and blend color warnings no longer name Flutter GPU.

## 0.1.0-dev.1

- First release: the renderer core shared by `ent_flutter` and `ent_opengl` (`GpuRenderer` and its GPU interface in
  `package:ent_renderer/gpu.dart`), with `EntView`, `OrbitControlsListener` and `FlutterPlatform`, which used to be
  in `ent_flutter`.
