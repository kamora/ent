# voxels

A voxel landscape to blast apart: rolling terrain raised from a generated heightmap (`VoxelWorld.addHeightmap`), walked
by a character of boxes (`lib/character.dart`: W, A, S, D or the arrows, Space to jump) whom the camera follows, turned
and zoomed with `OrbitControls`. A click or tap on the ground finds the voxel under the pointer (`PointerInput`,
`Raycaster.setFromCamera`, `VoxelWorld.pick`), and the character throws a rocket at it (`lib/rocket.dart`), which flies
an arc and bursts at the first voxel it meets: a crater (`VoxelWorld.removeSphere`) whose voxels fly out as debris
(`VoxelDebris`); the bottom layer is bedrock and stays. The rocket whooshes as it flies and its blast is heard from
where it lands, by HRTF (`ent_audio`'s `NativeAudioContext`, `PositionalAudio`, with sounds made in code in
`lib/sound.dart`); headphones make it clearest. KeyR raises a fresh landscape.

It runs on macOS, iOS and Android. The app chooses the renderer per platform, in `createRenderer` (`lib/main.dart`)
and in the `renderers` map of `ent_shaders.json`: `ent_flutter`'s `FlutterGpuRenderer` on macOS and iOS, and
`ent_opengl`'s `OpenGLRenderer` on Android, where Flutter GPU draws only on Vulkan, which many phones lack. Flutter
GPU must be enabled on Apple platforms: `macos/Runner/Info.plist` and `ios/Runner/Info.plist` already set
`FLTEnableFlutterGPU` and `FLTEnableImpeller` to `true` (see `packages/ent_flutter/README.md`).

```sh
flutter run -d macos
```

On a phone, pass its id from `flutter devices` to `-d`. Phones show touch controls (`lib/touch_controls.dart`): a
`Joystick` in the bottom left corner walks the character, a Jump button in the bottom right makes it jump, and a tap
on the ground fires.

On a fresh checkout or after `flutter clean`, build the app once (`flutter build macos --debug`, or any `flutter run`)
before the device test: it looks for the shader bundle before the build hook has made it.

```sh
flutter test integration_test/landscape_test.dart -d macos
flutter test integration_test/sound_test.dart -d macos
flutter test integration_test/character_test.dart -d macos
flutter test integration_test/touch_test.dart -d macos
```

The same tests run on a phone with its id in place of `macos`; run them one file at a time.

The character's and the rocket's movement are tested without a GPU:

```sh
flutter test test
```

The sound test plays on the device's output at a master volume of 0, so it is silent.
