## 0.2.2

- `GpuRenderer.dynamicResolution`, off by default, makes an `EntView` move `renderScale` by itself to keep frames in
  time, as games' dynamic resolution: down a step while frames run late, back up, as far as 1, while they keep
  within a 60th of a second, never below `GpuRenderer.lowestScale` (0.5 by default). It goes by the mean time of the
  latest 15 frames but their slowest two, so a hitch now and then moves nothing, and a step up that frames could not
  keep to doubles the wait before the next try. On a 2560 × 1378 window of a valley with shadows and bloom it took
  an M1 from 38 to about 48 frames a second, settling at a scale of 0.7 to 0.75.

## 0.2.1

- Static batches keep each scene's branches and joined meshes apart. Before, drawing a second scene in a frame, as
  post-processing passes, a minimap or a heads-up display do, made the batches forget the first scene's static
  branches and join all their squares again on its next frame: a map of static villages drawn through an
  `EffectComposer` fell from 60 to 6 frames a second. `StaticBatches.begin` takes the scene, which a render list
  passes.
- `GpuRenderer.renderScale`, from 0.25 to 1 (1 by default), draws the scene at that fraction of the frame's width
  and height, as games' render scale: an `EntView` scales the smaller frame up to fill its box, smoothed, and its
  widgets on top stay sharp. On a 2560 × 1378 window of a valley with shadows and bloom, 0.67 took an M1 from 37 to
  58 frames a second.

## 0.2.0

- On `ent` 0.2.0: static batches gather a static branch at its first render and again only after `refresh()`,
  instead of comparing every static mesh with what it was each frame; a refresh that changes nothing joins nothing. A
  branch whose shown pieces are all joined is left out of the render list's walk and the shadow walk; one holding a
  light or a mesh drawn as it is, such as an instanced mesh, is still walked. Hiding, removing or adding the top of a
  branch shows at once. `StaticBatches.take` gives way to `enter`, `takes` and `skips`.
- Textures in plain RGBA rows of their own type, such as a skeleton's bone texture uploaded every frame, are copied in
  one go instead of one value at a time, and spares of one shape are kept up to 1 MiB (never fewer than 8), so a crowd
  of skeletons no longer creates new GPU textures every frame.
- Within 0.2 the API only grows; a change that breaks it comes with 0.3.0.

## 0.1.4

- `FlutterImageCanvas` writes real JPEG and WebP, through the `image` package (a new dependency), as a browser's
  canvas does without a quality argument: a JPEG at quality 92, over black since JPEG has no alpha, and a lossy WebP
  at quality 80 that keeps alpha. A texture `GLTFExporter` is asked to save as JPEG or WebP is no longer PNG bytes
  under that label. Any other type is still written as PNG.

## 0.1.3

- On `ent` 0.1.2: `FlutterImageCanvas`, the canvas `GLTFExporter` draws and encodes textures on, installed by
  `FlutterPlatform.install()` into `ImageUtils.canvas`. Images are scaled bilinearly and written as PNG; a JPEG or WebP
  is written as PNG too, as a browser does for a type it can't write.
- A frame costs about a sixth less CPU: a static mesh keeps its batch key until it changes, and static meshes are
  gathered on the render list's own walk of the scene; textures replaced while drawing (a skinned mesh's bone
  texture, for one) are reused once their frame is done instead of made anew; lights are written once a frame for
  each shader, and only the shadow fields for each draw.

## 0.1.2

- Static batching, as Unity's: meshes marked `Object3D.static` that share the very same material are joined, within
  each square of the map (`renderer.statics.cell`, 64 metres by default), into one mesh the renderer draws instead of
  them, in the frame and the shadow pass alike. The scene graph keeps the meshes themselves. A square is joined again
  when what it holds changes; skinned, instanced, batched, multi-material and transmissive meshes are drawn as they
  are.

## 0.1.1

- On `ent` and `ent_shaders` 0.1.1: an `InstancedMesh`'s `instanceColor` reaches the shaders with alpha (a
  three-component one is uploaded with alpha 1), and its `instanceUv` per instance, (0, 0, 1, 1) without one.

## 0.1.0

- The first stable version, on `ent` and `ent_shaders` 0.1.0. Within 0.1 its API only grows; a change that breaks it
  comes with 0.2.0.
- A conditional that is the whole value of a `return` is written as two cases, with no change in behaviour.

## 0.1.0-dev.11

- `GpuRenderer.preferFastCores` (off by default; Android only, ignored elsewhere): an `EntView` holds the thread that
  runs its frames on the phone's fastest cores, those with the highest max clock, at least two. Android mostly runs
  that thread on the efficient cores; in the voxels example on a Galaxy A22, the frame rate went from about 21.5 to
  27.5–28.5 fps with it on.

## 0.1.0-dev.10

- Instance buffers held in a `Float32List`, as `InstancedMesh`'s matrices and colors are, go to the GPU as they are,
  without a copy value by value. In the voxels example on a Galaxy A22, that copy took close to half of the CPU
  samples on the main thread.

## 0.1.0-dev.9

- **Breaking:** `GpuRenderer.chooseQuality` is gone. With `autoQuality` on, `EntView` picks the level with a test
  round of real frames before play, `onFrame` included, at medium and, if they come at 30 frames per second, at high;
  it sets the highest level that fits, else low, and calls `onQualityChosen`. Until then its `cover` hides the frames:
  black, or a widget the app passes, such as a loading screen. On a Galaxy A22 the round takes 3 s and picks low.

## 0.1.0-dev.8

- Needs `ent_shaders` 0.1.0-dev.4. `renderer.quality`: `Quality.high` draws everything the scene asks; `medium` draws
  at most 1 pixel per logical pixel (`drawingPixelRatio`; `EntView` scales the frame up) and standard and physical
  materials as lambert, without transmission; `low` is medium without shadows. Lower levels need the registry's
  `"quality": true`; a missing lambert variant draws its material as at high, with one warning.
- `chooseQuality(scene, camera)` renders the scene at medium and, if it fits the frame budget (30 fps by default), at
  high, and keeps the best level that fits. With `autoQuality` (off by default) `EntView` runs it before its first
  frame. On a Galaxy A22 the voxels demo gets low in 2.8 s and runs at about 18 fps instead of 4.
- `renderer.info.gpu` reports how long the GPU took per frame: `last`, and `average` over the last 30 frames.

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
