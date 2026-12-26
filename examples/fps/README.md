# fps

A first-person shooter in an industrial yard, opening full screen and paused. Escape plays, and the mouse looks around;
W, A, S, D or the arrows walk, Shift runs, Space jumps, a click fires, R reloads, ~ shows or hides the help, Escape
pauses again, and Command-Q quits. Warehouses, a concrete wall, a fence, containers, tanks, a pipe rack and crates stand
around and between, under a cloudy sky with a low sun, in a thick mist, with the sun's shadows. Both gloved hands hold a
big revolver out ahead, 6 rounds and 18 spare: a shot pulls the trigger, drops the hammer, turns the cylinder, kicks the
revolver up, flashes at the muzzle, and marks what it hits with a puff of dust. An empty revolver clicks and reloads:
the cylinder swings out, the spent casings are thrown out and fall to the ground, where they lie a few seconds, the
empty chambers wait, the left hand puts six fresh ones in one by one, and the cylinder closes and spins. The bottom
right corner shows a bullet for each round in the revolver, an outline for each empty chamber, and the spare rounds
under them.

Four creatures roam the yard, each about where it started, stopping to watch. One that sees you within 40 metres, or
hears a shot within 45, screams and runs at you, faster than you walk, stepping round what stops it, and never gives
up; it lunges when it reaches you. A lunge that lands takes a fifth of your health, a bar in the bottom left corner,
and reddens the edges of the view. One revolver round brings a creature down. With your health gone you are dead until
Play again starts over.

- `lib/yard.dart` lays the yard out from the pieces of the asset pack below.
- `lib/collision.dart` keeps the yard's triangles in columns and finds where a capsule overlaps them.
- `lib/walker.dart` is a body that walks: a capsule that runs, jumps and falls, pushed out of what it meets.
- `lib/player.dart` is the player's body, with the camera at its eyes.
- `lib/enemy.dart` is a creature: what it is doing, its animations, how it hunts, and how it falls.
- `lib/weapon.dart` hangs the arms and their revolver from the camera and plays its animation's two parts, a shot
  and the reload, with the fire and light at the muzzle.
- `tool/revolver.py` is the Blender script that makes `assets/revolver.glb` from the arms and revolver pack.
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

The arms and the revolver, `assets/revolver.glb`, are
[revolver animated](https://sketchfab.com/3d-models/revolver-animated-a34b6d0ddc774744bc3567d6afc0878f) by DJMaesen,
under [Creative Commons Attribution 4.0 International](https://creativecommons.org/licenses/by/4.0/). They were
converted from the pack's FBX to glTF by `tool/revolver.py`: its textures turned into glTF's (smoothness into roughness,
packed with metalness), its specular set back to the standard one, its textures scaled down to 1024 by 1024, its IK
poles left out, and an empty added where the player's eye sits.

The creatures, `assets/enemy.glb`, are [THE WRAPPED](https://codyanka.itch.io/the-wrapped) (Version 2) by Codyanka,
under [CC0 1.0 Universal](https://creativecommons.org/publicdomain/zero/1.0/). They were converted from the pack's
Blender file to glTF, its six animations baked, its lights, cameras and rig controls left out.

The sky, `assets/sky.png`, is `Panorama_Sky_08` of the
[Cloudy Skyboxes Pack](https://screamingbrainstudios.itch.io/cloudy-skyboxes-pack) by Screaming Brain Studios, under
[CC0 1.0 Universal](https://creativecommons.org/publicdomain/zero/1.0/). The file is unchanged but for its name.

The font of every text in the app, `assets/fonts/HandymandiFree.ttf`, is
[Handymandi Free](https://narehop.itch.io/handimandy-free) by Notokapixel, whose page says: "Feel free to use it on your
games without license." The file is unchanged.
