# fps

A first-person shooter in an industrial yard, opening full screen. A click captures the mouse to look around; W, A, S,
D or the arrows walk, Shift runs, Space jumps, a click fires, R reloads, Escape gives the mouse back, and Command-Q
quits. Warehouses, a concrete wall, a fence, containers, tanks, a pipe rack and crates stand around and between, under
an overcast sky, in a haze, with the sun's shadows. The gun is a .44 Magnum revolver, 6 rounds and 18 spare: a shot kicks it back, turns its
cylinder, flashes at the muzzle, and marks what it hits with a puff of dust. An empty revolver clicks and reloads: it
tilts to show its side, the cylinder swings out and throws the spent rounds out, the left hand comes up with a speed
loader and pushes six fresh rounds in, and the cylinder swings back. The rounds left are in the bottom right corner.

Four creatures roam the yard, each about where it started, stopping to watch. One that sees you within 40 metres, or
hears a shot within 45, screams and runs at you, faster than you walk, stepping round what stops it, and never gives
up; it lunges when it reaches you. A lunge that lands takes a fifth of your health, shown in the bottom left corner,
and reddens the edges of the view. One revolver round brings a creature down. With your health gone you are dead until
Play again starts over.

- `lib/yard.dart` lays the yard out from the pieces of the asset pack below.
- `lib/collision.dart` keeps the yard's triangles in columns and finds where a capsule overlaps them.
- `lib/walker.dart` is a body that walks: a capsule that runs, jumps and falls, pushed out of what it meets.
- `lib/player.dart` is the player's body, with the camera at its eyes.
- `lib/enemy.dart` is a creature: what it is doing, its animations, how it hunts, and how it falls.
- `lib/weapon.dart` hangs the arms from the camera, the revolver in the right fist, and plays a shot's recoil and fire
  and the reload, leading the left hand to the speed loader (two-bone IK on its upper arm and forearm).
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
flutter test integration_test -d macos
```

## Credits

The yard's models and textures, `assets/Industrial_exterior_v2.glb`, are the
[PSX Industrial Environment Asset Pack](https://godgoldfear.itch.io/psx-industrial-environment-asset-pack) by
godgoldfear, under [Creative Commons Attribution 4.0 International](https://creativecommons.org/licenses/by/4.0/).
The file is unchanged; the app lays its pieces out into a yard and draws its materials as non-metallic.

The revolver, `assets/revolver.glb`, is
[Smith & Wesson's 629 Classic .44 Magnum](https://gintoki1234.itch.io/smith-wessons-629-classic-44-magnum) by
Gintoki1234, under [Creative Commons Attribution 4.0 International](https://creativecommons.org/licenses/by/4.0/). It
was converted from the pack's FBX to glTF in Blender with its two animations, its textures scaled down to 512 by 512,
and its loose bullet, projectile and shell left out.

The arms, `assets/arms.glb`, are the rig of [PSX First Person Arms](https://drillimpact.itch.io/psx-first-person-arms-free)
(version 1.1.0) by Drillimpact, under [CC0 1.0 Universal](https://creativecommons.org/publicdomain/zero/1.0/); the file is
unchanged.

The creatures, `assets/enemy.glb`, are [THE WRAPPED](https://codyanka.itch.io/the-wrapped) (Version 2) by Codyanka,
under [CC0 1.0 Universal](https://creativecommons.org/publicdomain/zero/1.0/). They were converted from the pack's
Blender file to glTF, its six animations baked, its lights, cameras and rig controls left out.
