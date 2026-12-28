# fps

A first-person shooter in an industrial yard, opening full screen and paused. Escape plays, and the mouse looks around;
W, A, S, D or the arrows walk, Shift runs, Space jumps, a click fires, R reloads, ~ shows or hides the help, Escape
pauses again, and Command-Q quits. Warehouses, containers, tanks, a pipe rack and crates stand around and between,
closed in by a concrete wall behind them all, under a cloudy sky with a low sun, in a thick mist, with the sun's
shadows, and from the first time it plays, crying and moaning far off, one track fading into the next, and now and
again, ten seconds to two minutes apart, a distant yell, glass tapping, a metal screech or a child's laugh. Footsteps go
with everyone who walks or runs: yours, quietly, and the creatures', from where they are. You breathe slowly, and pant
while you run. Both gloved hands hold a big revolver out ahead, 6 rounds and 30 spare: a shot pulls the trigger, drops
the hammer, turns the cylinder, kicks the revolver up, flashes at the muzzle, and marks what it hits with a puff of
dust. An empty revolver clicks and reloads: the cylinder swings out, the spent casings are thrown out and fall to the
ground, where they lie a few seconds, the empty chambers wait, the left hand puts six fresh ones in one by one, and the
cylinder closes and spins. The bottom right corner shows a bullet for each round in the revolver, an outline for each
empty chamber, and the spare rounds under them.

Four wrappers roam the yard, each about where it started, stopping to watch. One that sees you within 40 metres, or
hears a shot within 45, screams and runs at you, faster than you walk, stepping round what stops it, and never gives up;
it lunges when it reaches you. A lunge that lands takes a fifth of your health, a bar in the bottom left corner, reddens
the edges of the view and makes you cry out; from a fifth wounded you hear your heart, louder as the wounds grow. With
your health gone you are dead until Play again starts over. Where a round hits counts: in the head it takes three of a
creature's health, in the chest two, anywhere else one; every creature has three but the doll, which has six, and one a
round does not fell flinches. A wrapper screams, strikes, cries out when hurt and dies aloud. Two dolls wander slowly
about two quiet corners, stopping to stand still. One that sees you, or hears a shot, freezes a second, staring, then
walks at you, faster than you walk but slower than you run, and never stops; within reach it stops half a second, then
claws at you, the claw landing as it swings through, for a fifth of your health too. A doll has its own voice too, and a
round throws electric sparks off it rather than blood. A two-headed scissorman, on stilts with blades for hands, 2.5
metres tall, idles on the west side. One that sees you, or hears a shot, rears up and runs at you, faster than you walk
but slower than you run, and slashes within reach, for a fifth of your health; felled, he dies his own death. His stilts
clack as he goes, and he too screams, strikes, cries out when hurt and dies aloud. Five zombies, women in white, stand
about the map, swaying as zombies do, or drift very slowly, floating: behind the east warehouses, inside the east
warehouse that stands open and the shed, in the south-east corner and in the yard's north-west. One that sees you, or
hears a shot, freezes a second, then shambles at you, at a quarter of your walking speed, and claws within reach, for a
fifth of your health; each too screams, strikes, cries out when hurt and dies aloud. A felled wrapper, doll, scissorman
or zombie comes back where it first stood twenty seconds later, once you are 30 metres from there.

- `lib/yard.dart` lays the yard out from the pieces of the asset pack below.
- `lib/collision.dart` keeps the yard's triangles in columns and finds where a capsule overlaps them.
- `lib/walker.dart` is a body that walks: a capsule that runs, jumps and falls, pushed out of what it meets.
- `lib/player.dart` is the player's body, with the camera at its eyes.
- `lib/enemy.dart` is a wrapper, a doll, a scissorman or the zombie: what it is doing, its animations and voices, the
  parts of its body a round can hit, how it hunts, and how it falls.
- `lib/steps.dart` plays a body's footsteps, walking or running, at its pace, and the player's breathing and heartbeat.
- `lib/weapon.dart` hangs the arms and their revolver from the camera and plays its animation's two parts, a shot
  and the reload, with the fire and light at the muzzle.
- `tool/revolver.py` is the Blender script that makes `assets/revolver.glb` from the arms and revolver pack.
- `tool/doll.py` is the Blender script that makes `assets/doll.glb` from the Scary Doll pack and the zombie scratch of
  the Universal Animation Library 2, moved onto her skeleton.
- `tool/zombie.py` is the Blender script that makes `assets/zombie.glb` from her download and three zombie
  animations of the Universal Animation Library 2, moved onto her skeleton.
- `tool/retarget.py` moves the Universal Animation Library 2's animations onto another skeleton, for those two scripts.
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

The wrappers, `assets/wrapper.glb`, are [THE WRAPPED](https://codyanka.itch.io/the-wrapped) (Version 2) by Codyanka,
under [CC0 1.0 Universal](https://creativecommons.org/publicdomain/zero/1.0/). They were converted from the pack's
Blender file to glTF, its six animations baked, its lights, cameras and rig controls left out.

The dolls, `assets/doll.glb`, are the Scary Doll asset (`ScaryDoll_Asset.zip`), under
[CC0 1.0 Universal](https://creativecommons.org/publicdomain/zero/1.0/). They were converted from the pack's FBX to
glTF by `tool/doll.py`: its body and face textures hooked up, scaled down to 512 by 512 and drawn pixelated, its one
animation named Walk, and the zombie scratch below added for her attack.

The scissorman, `assets/scissorman.glb`, is [Scissorman](https://goth-scarecrow.itch.io/scissorman) by Goth Scarecrow,
under [CC0 1.0 Universal](https://creativecommons.org/publicdomain/zero/1.0/). The file is the pack's glTF without the
three animations the game doesn't use, ChargeAttack, Defense and SimplesAttack2; the app scales it, turns it, and lifts
its death, which sinks through the floor, back onto the ground.

The sky, `assets/sky.png`, is `Panorama_Sky_08` of the
[Cloudy Skyboxes Pack](https://screamingbrainstudios.itch.io/cloudy-skyboxes-pack) by Screaming Brain Studios, under
[CC0 1.0 Universal](https://creativecommons.org/publicdomain/zero/1.0/). The file is unchanged but for its name.

The zombie, `assets/zombie.glb`, is
[The Unvermeidlich (Ghost) [Darkness Of Eclipse]](https://sketchfab.com/3d-models/the-unvermeidlich-ghost-darkness-of-eclipse-b7ebe2b137454ca88137b636c95f689e)
by Memorie, under [Creative Commons Attribution 4.0 International](https://creativecommons.org/licenses/by/4.0/). It was
converted from the download's FBX to glTF by `tool/zombie.py`: its colour textures hooked up and scaled down to 512 by
512, its other maps left out, the two of its animations the game uses kept, Stalking 2 and Stalking 3, and the rest
left out.

The zombie's library animations in `assets/zombie.glb`, `Zombie_Idle_Loop`, `Zombie_Walk_Fwd_Loop` and `Zombie_Scratch`,
and the dolls' `Zombie_Scratch` in `assets/doll.glb`, are from
[Universal Animation Library 2](https://quaternius.com/packs/universalanimationlibrary2.html) (Standard) by Quaternius,
under [CC0 1.0 Universal](https://creativecommons.org/publicdomain/zero/1.0/). `tool/retarget.py` bakes them onto the
zombie's and the doll's skeletons, whose bones have other names and whose rest poses differ from the library's.

The sounds, every `assets/*.mp3`: the breathing, the footsteps, the crying and moaning far off, the distant yell, the
glass tapping, the metal screech, the child's laughs, the wrappers', the dolls', the scissorman's and the zombie's
screams, strikes, cries and deaths, the scissorman's clacking steps, and the player's cry and heartbeat, are from [Must
Have Horror Sound Effects](https://yourpalrob.itch.io/must-have-horror-sound-effects) by YourPalRob, whose terms allow
their use in any project, without credit, and forbid reselling, redistributing or repackaging them as standalone files.
They were converted from the pack's files to MP3. The shots' sounds are made in code.

The font of every text in the app, `assets/fonts/HandymandiFree.ttf`, is
[Handymandi Free](https://narehop.itch.io/handimandy-free) by Notokapixel, whose page says: "Feel free to use it on your
games without license." The file is unchanged.
