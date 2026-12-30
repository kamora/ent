## 0.2.1

- `OBJLoader` reads Wavefront OBJ files (meshes, lines, points, vertex colors and material groups) into an
  `OBJGroup`, which lists the material libraries its `mtllib` lines name; MTL materials are not read yet.

## 0.2.0

- Breaks 0.1's `Object3D.static`: a static branch no longer follows its changes by itself. Its world matrices are
  computed at its first render and again only after `refresh()`, which may be called on any object in it, and each
  frame's `updateMatrixWorld` skips the rest of the branch. Any change inside it (moving, hiding, adding or removing
  an object, another material or geometry) must be followed by `refresh()`; until then it may or may not show. Debug
  builds warn once per object about a change left without it. Animation tracks and the move, turn, face and scale
  tweens aimed at a static branch are not applied, with one warning each. `refreshes` counts the calls, for renderers.
  Within 0.2 the API only grows; a change that breaks it comes with 0.3.0.

## 0.1.2

- `GLTFExporter` writes a scene, objects or animation clips as glTF (JSON) or GLB: nodes, meshes and their groups,
  materials with every extension the loader reads, textures with their samplers and transforms, cameras, punctual
  lights, animations (morph-target tracks merged), skins, morph targets, GPU instancing, and custom extensions from
  `userData` and `GLTFExporterPlugin`s. Images go through `ImageUtils.canvas`, an `ImageCanvas` a platform package
  supplies; without one, a scene with textures can't be exported.
- `GLTFLoader` reads `EXT_mesh_gpu_instancing`: a node becomes an `InstancedMesh` for each primitive, with its
  instances' colours and other attributes; lines and points stay as they are.

## 0.1.1

- Two Ent extensions to `InstancedMesh`, for particles: an `instanceColor` of item size 4 gives each instance an alpha
  (`setColorAt` and `getColorAt` keep to the attribute's item size, so `setColorAt` leaves the alpha as it is), and
  `instanceUv` gives each instance its uv offset and scale, as a texture sheet's frame. A three-component
  `instanceColor` and a mesh without `instanceUv` draw as before.

## 0.1.0

- The first stable version: the API of 0.1.0-dev.9, unchanged. Within 0.1 it only grows; a change that breaks it comes
  with 0.2.0.
- A conditional that is the whole value of a `return` is written as two cases, with no change in behaviour.

## 0.1.0-dev.9

- `VoxelWalker` moves an object through a `VoxelWorld` as an upright box under gravity: it stands on the voxels under
  it, any voxel in its way stops it, it climbs steps up to `step` voxels high on its own and `jump`s onto anything
  higher, and it lands even when a long frame carries it more than a voxel down.
- The README says Ent Engine is inspired by three.js.

## 0.1.0-dev.8

- `VoxelDebris.update` leaves the instances alone while no piece flies, so an idle `VoxelDebris` no longer has the
  renderer send its matrices and colors again every frame.

## 0.1.0-dev.7

Names frozen for 0.1.0, which renames and removes public API. Ent is a game engine based on three.js: most of its API
follows three.js, but compatibility is not a goal.

- Game layer: `Game.cancelAll` is `cancelOwned`, the `resize` tween is `scale`, and the `Easing` typedef is gone
  (easings are plain `double Function(double t)`, and it clashed with Flutter's `Easing`). `Game.frame` moves the game
  on by at most `longest` (0.1 s) a frame, so a long pause doesn't leap the game ahead.
- Input: every analog source runs from -1 to 1, right and up positive. Gamepad sticks are `'GamepadLeftStickX'`/`'Y'`
  and `'GamepadRightStickX'`/`'Y'`.
- Voxels: `VoxelWorld.removeSphere` returns `Voxel` records, which `VoxelDebris.spawn` takes; `pendingCount` replaces
  `dirtyChunks`.
- Audio: `Audio` and `PositionalAudio` are `Sound` and `PositionalSound`. The `WebAudio…` interfaces take Web Audio's
  own names (`AudioNode`, `AudioParam`, `GainNode`, `AudioBuffer`, `AudioBufferSourceNode`, `PannerNode`,
  `AnalyserNode`, `AudioContextListener`, `AudioDecodingContext`), and `AudioContext` is the context interface itself,
  with `platform`, `getContext()` and `setContext()`. `AudioBuffer` gains `numberOfChannels`, `sampleRate`, `length`
  and `getChannelData`; `AnalyserNode` gains `smoothingTimeConstant`, `minDecibels`, `maxDecibels` and
  `getFloatFrequencyData`.
- No web names: `WebGLRenderTarget` is `RenderTarget`, `WebGLCubeRenderTarget` is `CubeRenderTarget`,
  `WebGLCoordinateSystem` and `WebGPUCoordinateSystem` are `GLCoordinateSystem` and `GPUCoordinateSystem`, and the
  controls' `domElement` is `element`.
- Removed, as nothing outside a browser can supply them: `VideoTexture`, `VideoFrameTexture`, `HTMLTexture` and their
  platforms, `CanvasTexture` (use `Texture(image)..needsUpdate = true`), `GLBufferAttribute`, `GLSL1`, `GLSL3`, and
  `Sound.setMediaElementSource`/`setMediaStreamSource`.
- `CubeCameraRenderer.render` returns nothing.

## 0.1.0-dev.6

- `Input.pointer`: the pointer's position from the sources `'PointerX'` and `'PointerY'`, in normalized device
  coordinates for `Raycaster.setFromCamera`; the pointer's buttons are the sources `'Pointer'`, `'PointerSecondary'`
  and `'PointerMiddle'`.
- `VoxelDebris`: removed voxels as flying pieces, one instanced mesh, falling and bouncing off a `VoxelWorld`'s voxels
  and shrinking away.

## 0.1.0-dev.5

- `VOXLoader`, the reference's loader for MagicaVoxel files: models (`VOXChunk`) and version 200 scene graphs, with
  `VOXLoader.buildMesh` (greedy meshing, vertex colors) and `VOXLoader.buildData3DTexture`.
- `VoxelWorld`, Ent's own design: voxels on an unbounded grid, drawn by chunk meshes rebuilt after changes within a
  count or time budget; `pick` finds the voxel a ray hits (`VoxelHit`), `removeSphere` empties a ball of voxels;
  `addHeightmap` builds terrain from an image's heights and colors.

## 0.1.0-dev.4

- A game layer, Ent's own design: `Game`, a game loop driven by a frame tick, with pause and time scale; `Task`s
  (`after`, `every`, `everyFrame`) owned by scene objects; tweens (`move`, `turn`, `face`, `resize`, `fade`, `tween`)
  with delays and `Ease` curves; `Input`, an input map of actions and axes over named sources.
- Every public member has a doc comment.

## 0.1.0-dev.3

- Internal: conditional expressions test one condition each (a JS `value || fallback` on numbers is one helper);
  behaviour unchanged, every fixture number the same.

## 0.1.0-dev.2

- Test-only members, marked `@visibleForTesting` (new dependency: `package:meta`), where the tests read state the
  reference keeps private: `Camera.reversedDepth=`, `Euler.onChangeCallback`, `Quaternion.onChangeCallback`,
  `Interpolant.cachedIndex`, `CubicInterpolant`'s weights and offsets, `StereoCamera.cache`, `FrustumArray.frustums`
  and `count`, `Audio.progress`, `AnimationAction.loopCount` and `startTime`, `ColorManagement.getMatrix`,
  `Earcut.deviation` and `flatten`, `BatchedMesh.multiDrawBytesPerElement`, `mergedDrawCount` and
  `updateDrawParameters`, `LightShadow.updateMatrix`. The analyzer warns when code outside tests uses them.
- The tests no longer use `dart:mirrors`, deprecated in Dart 3.14.

## 0.1.0-dev.1

- First release: the scene graph, math, cameras, geometries, materials, lights and shadows, animation, `GLTFLoader`,
  `HDRLoader` and the core loaders, `OrbitControls` and `MapControls`, and `EffectComposer` with its passes.
