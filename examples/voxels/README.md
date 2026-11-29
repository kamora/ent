# voxels

A voxel landscape to blast apart, drawn by `ent_flutter`'s `FlutterGpuRenderer` on macOS: rolling terrain raised
from a generated heightmap (`VoxelWorld.addHeightmap`), walked by a character of boxes (`lib/character.dart`: W, A,
S, D or the arrows, Space to jump) whom the camera follows, turned and zoomed with `OrbitControls`. A click or tap on
the ground finds the voxel under the pointer (`PointerInput`, `Raycaster.setFromCamera`, `VoxelWorld.pick`), and the
character throws a rocket at it (`lib/rocket.dart`), which flies an arc and bursts at the first voxel it meets: a
crater (`VoxelWorld.removeSphere`) whose voxels fly out as debris (`VoxelDebris`); the bottom layer is bedrock and
stays. The rocket whooshes as it flies and its blast is heard from where it lands, by HRTF (`ent_audio`'s
`NativeAudioContext`, `PositionalAudio`, with sounds made in code in `lib/sound.dart`); headphones make it clearest.
KeyR raises a fresh landscape.

Flutter GPU must be enabled: `macos/Runner/Info.plist` already sets `FLTEnableFlutterGPU` and `FLTEnableImpeller` to
`true` (see `packages/ent_flutter/README.md`).

```sh
flutter run -d macos
```

On a fresh checkout or after `flutter clean`, build the app once (`flutter build macos --debug`, or any `flutter run`)
before the device test: it looks for the shader bundle before the build hook has made it.

```sh
flutter test integration_test/landscape_test.dart -d macos
flutter test integration_test/sound_test.dart -d macos
flutter test integration_test/character_test.dart -d macos
```

The character's and the rocket's movement are tested without a GPU:

```sh
flutter test test
```

The sound test plays on the Mac's output device at a master volume of 0, so it is silent.
