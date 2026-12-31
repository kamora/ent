# Roadmap

Status is measured, never declared: behavioural parity (reference fixtures and ported tests), rendering parity and
platform parity are reported separately. Ent is inspired by three.js, whose r187 stays the reference: in most cases Ent
behaves and draws as it does, and where Ent differs on purpose, the row is in `docs/compatibility-exceptions.md`. The
frame checks stay strict, and a difference that is understood is recorded per scene with its reason.

## Where it stands

Every package is on pub.dev, stable since 0.1.0. `ent`, `ent_renderer`, `ent_flutter` and `ent_opengl` are on 0.2,
whose 0.2.0 broke only `Object3D.static` (a static branch shows its changes after `refresh()`): within 0.2 the public
API only grows, and a change that breaks it comes with 0.3.0. `ent_physics` and `ent_particles` are at 0.1.0, and
`ent_behaviors`, what a level's objects do as Ent Lab names them, is a preview at 0.1.0-dev.1. `ent_opengl` draws
through `wrangle` 1.0.0, our ANGLE build.

- `ent`: math, core, cameras, objects, geometries, materials, lights, textures and animation, with GLTFLoader,
  GLTFExporter, HDRLoader, OBJLoader, OrbitControls and EffectComposer (render, FXAA, vignette, copy, bloom and output
  passes), checked against values the reference produced (`fixtures/values/`). A game layer (`Game` with pause and time scale, tasks
  owned by scene objects, tweens, an `Input` map over named sources) and voxels (`VOXLoader`, `VoxelWorld` with
  greedy chunk meshes, picking and carving, `VoxelDebris`, `VoxelWalker`).
- `ent_shaders`: the GLSL every renderer shares and the variant scheme (pure Dart). Each renderer package compiles
  them into its own bundle with its own build hook when the app is built; nothing compiles at runtime.
- `ent_impeller`: the toolchain of both renderers on Impeller's shader compiler: it runs `impellerc`, keeps the
  backends a renderer draws with, and reads a bundle back.
- `ent_renderer`: the renderer core both renderers share (render lists, programs, lights, shadows, textures,
  environment maps, passes), written against the small GPU interface of `package:ent_renderer/gpu.dart`, and the
  Flutter side: `EntView`, which can choose a quality level from a test round of real frames before the scene shows,
  and the input widgets `KeyboardInput`, `PointerInput`, `Joystick` and `TouchButton`.
- `ent_flutter`: `FlutterGpuRenderer` on Flutter GPU. About 160 scenes are compared pixel by pixel with the reference's
  frames from headless Chrome (2/255 per channel, edge pixels within 1 px, at most 0.5% of pixels): shadows, PBR and
  physical materials, environment maps, skinning, morphs, instancing, render targets, MSAA, post-processing, depth
  textures, viewport and scissor, and ten Khronos glTF sample models.
- Metal on the M1 matches except for recorded allowances (`test/parity.dart`: `mipmaps`, `ties`); the iPhone 11 has
  three more (`ios`). Under flutter_tester (Impeller on Vulkan through SwiftShader) scenes that SwiftShader filters or
  rasterizes differently run on Metal only (`swiftShader`).
- `ent_opengl`: `OpenGLRenderer` on OpenGL ES 3, on ANGLE on macOS and the system's OpenGL ES on Android
  (`docs/opengl.md`). It passes the same scenes on the M1 with no `mipmaps` allowances; on macOS 27 four scenes have
  allowances of their own (`macos27`), as Chrome there draws them alike. Completion is reported by GPU fences, so
  nothing waits for the GPU.
- `ent_audio`: plays `ent`'s `Sound`, `PositionalSound` (with HRTF) and `AudioAnalyser` on miniaudio, checked against
  Chrome's renders (`docs/audio.md`).
- Devices: the iPhone 11 runs `ent_flutter`'s parity scenes with its three allowances. A Galaxy S10 and a Galaxy A22
  run `ent_opengl`: 151 scenes pass, and the 12 that differ from the M1's frames are traced to their GPUs (Mali-G76
  and G52), most of them where Chrome on the same phone differs alike. The voxels example runs at 60 fps on the
  iPhone 11 and the M1, about 56 on the S10 and about 28 on the A22.
- CI: `.github/workflows/ci.yml` runs a host job (format, analysis, the tests of `ent`, `ent_shaders`, `ent_impeller`,
  `ent_audio` and `ent_renderer`, `ent_flutter`'s flutter_tester suite), a Metal job (the parity suite, getting started
  and the viewer) and an OpenGL job (`ent_opengl`'s tests, then the cube example's backend, surface and parity tests on
  ANGLE), all on GitHub's `macos-15` runner, for pushes to master and pull requests.
- Releases: `tool/release/` rehearses one on a local pub server (every package published there, fresh apps built
  and run against them) and checks each archive on pub.dev against its commit (`tool/release/README.md`).

## Next

The order is not decided yet. The directions in view:

- Platforms: Windows (ANGLE on Direct3D) and Linux (the system's OpenGL ES) for `ent_opengl`; both need a machine to
  build and test on. Flutter GPU cannot draw on either today.
- The game layer: collision between characters and meshes, physics, and more of what a game needs above the
  renderer (sky, water, particles, navigation).

## Known gaps

Rendering:

- Multiple render targets (`count > 1`) are ignored with a warning.
- On Flutter GPU, mip levels are built on the CPU; the reference's ANGLE builds them on the GPU, which is behind the
  `mipmaps` allowances (E-MIPFILTER). A GPU build matches its first level, not the deeper ones. `ent_opengl` builds
  them on the GPU and needs no allowance.
- `ent_opengl`: no readback of non-8-bit textures; iOS, Windows and Linux not yet (`docs/opengl.md`, Limits).
- BoxTextured is skipped: 2 pixels at 3/255, the GPU's level of detail, cause unknown.
- Shadows: PCF on point lights is checked on Metal only (filtering across cube seams under SwiftShader); no point
  scene with a non-zero bias, no ShadowMaterial scene with a point light; `customDistanceMaterial` not checked.
- Steep highlights at low roughness differ 3–7/255 from Chrome, so scenes keep roughness ≥ 0.45
  (docs/flutter-gpu.md).
- FloatType render targets sampled linearly stay unfiltered on GPUs without float filtering (the A13).
- Lines, points and sprites in depth textures; transmission inside a viewport.

Devices:

- Flutter GPU on Android has run nothing by default; a phone where Impeller picks Vulkan is needed. Both test phones
  fall back to OpenGL ES (Galaxy A22, MediaTek; Galaxy S10, Exynos 9820), and Flutter never picks Vulkan on an
  emulator; the S10 forced to Vulkan (debug builds only) draws correctly. They run `ent_opengl` instead.
- Flutter GPU is still a preview feature of Flutter, off by default (`packages/ent_flutter/README.md`, Requirements).
- The voxels example stays below 30 fps on the Galaxy A22, limited by its GPU (about 19 ms a frame, not profiled).

Performance, for when an app needs more than a few hundred separate draws at 60 fps on the iPhone 11 (one
InstancedMesh holds 60 fps at 2000):

- Uniform members resolved once into int fields (a guess: 4–6% of `render`).
- Uniform blocks split by per-object, per-material and per-frame members and filled only when they change, as the
  reference does (a guess: up to about 30%).
- GPU time per frame, and the cost of MSAA, are not measured.

Linux (not in this release): flutter_tester on GitHub's `ubuntu-latest` passes every test but crashes (segmentation
fault) while shutting down after `parity_test.dart`; cause unknown. No renderer's hook builds for Linux yet, so its
bundles are empty there; which backends Linux keeps is decided when it is supported.

Tooling: on a fresh checkout an app's device tests need one build first (Flutter collects assets before the shader
hook runs on that path; `docs/flutter-gpu.md`, "Flags"). Data assets would remove it once Flutter stable has them.

Content: MetalRoughSpheres (11.2 MB, not fetched); Draco, KTX2/Basis, sheen and anisotropy are not supported.
