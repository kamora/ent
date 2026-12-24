# fps

A first-person walk through an industrial yard, pistol in hand. A click captures the mouse to look around; W, A, S, D
or the arrows walk, Shift runs, Space jumps, a click fires, and Escape gives the mouse back. Warehouses, a concrete
wall, a fence, containers, tanks, a pipe rack and crates stand around and between, under an overcast sky, in a haze,
with the sun's shadows. A shot kicks the pistol back, works its slide, flashes at the muzzle, throws a shell out to the
right, and marks what it hits with a puff of dust.

- `lib/yard.dart` lays the yard out from the pieces of the asset pack below.
- `lib/collision.dart` keeps the yard's triangles in columns and finds where a capsule overlaps them.
- `lib/player.dart` is the walker: a capsule that runs, jumps and falls, pushed out of what it meets, with the camera
  at its eyes.
- `lib/weapon.dart` hangs the right arm from the camera, the pistol in its fist, and plays a shot's recoil, slide,
  fire and shell.
- `lib/shots.dart` makes the shots' sounds in code and marks where they hit.
- `lib/mouse.dart` and `macos/Runner/MainFlutterWindow.swift` capture the mouse: the cursor hides and holds still, and
  each move's raw distance turns the view.

It runs on macOS, drawn by `ent_flutter`'s `FlutterGpuRenderer`. Flutter GPU must be enabled: `macos/Runner/Info.plist`
already sets `FLTEnableFlutterGPU` and `FLTEnableImpeller` to `true` (see `packages/ent_flutter/README.md`).

```sh
flutter run -d macos
```

On a fresh checkout or after `flutter clean`, build the app once (`flutter build macos --debug`, or any `flutter run`)
before the device test: it looks for the shader bundle before the build hook has made it.

```sh
flutter test integration_test/yard_test.dart -d macos
```

## Credits

The yard's models and textures, `assets/Industrial_exterior_v2.glb`, are the
[PSX Industrial Environment Asset Pack](https://godgoldfear.itch.io/psx-industrial-environment-asset-pack) by
godgoldfear, under [Creative Commons Attribution 4.0 International](https://creativecommons.org/licenses/by/4.0/).
The file is unchanged; the app lays its pieces out into a yard and draws its materials as non-metallic.

The pistol, `assets/pistol.glb`, is [Glock 19 Gen 4](https://gintoki1234.itch.io/glock-19-gen-4) by Gintoki1234, under
[Creative Commons Attribution 4.0 International](https://creativecommons.org/licenses/by/4.0/). It was converted from
the pack's FBX to glTF in Blender, its textures scaled down to 512 by 512, and its loose bullet and cartridge left out.

The arms, `assets/arms.glb`, are the rig of [PSX First Person Arms](https://drillimpact.itch.io/psx-first-person-arms-free)
(version 1.1.0) by Drillimpact, under [CC0 1.0 Universal](https://creativecommons.org/publicdomain/zero/1.0/); the file is
unchanged.
