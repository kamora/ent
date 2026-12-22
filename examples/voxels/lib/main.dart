// A voxel landscape to blast apart: rolling terrain built from a generated heightmap, with trees, rocks and a lake,
// under a sky with drifting clouds, in sunlight that casts shadows and fades into fog. A character of voxels walks it
// (WASD or the arrows, Space to jump onto anything higher; on phones a joystick and a Jump button) while the camera
// follows, turned with OrbitControls (drag to turn, pinch or scroll to zoom). A click or tap on the ground fires a
// rocket at it from the launcher on the character's back: it rises straight out of the barrel, then turns to the spot,
// trailing smoke, and blows a crater where it comes down: the voxels fly out as debris, down to the bottom layer, which
// is bedrock, in fire and smoke with a flash that shakes the view, and the sound of the blast from where it opens; KeyR
// raises a fresh landscape. The character has health, shown as a bar in the corner: falls of more than 3 voxels, blasts
// within 10 and more than 3 seconds in the water hurt it, and once it is gone the game is over, until Play again (or
// Enter) starts a fresh one, or Exit closes the app. A few woolly creatures wander the landscape on their
// own, and run from a blast that throws them.

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ent_audio/ent_audio.dart';
import 'package:ent_flutter/ent_flutter.dart';
import 'package:ent_opengl/ent_opengl.dart' show OpenGLRenderer;
import 'package:ent_renderer/ent_renderer.dart' show GpuRenderer;
import 'package:flutter/widgets.dart' hide Color, Texture;

import 'character.dart';
import 'clouds.dart';
import 'critter.dart';
import 'effects.dart';
import 'game_over.dart';
import 'loading.dart';
import 'health_bar.dart';
import 'nature.dart';
import 'rocket.dart';
import 'sound.dart';
import 'touch_controls.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  NativeAudioContext.install();

  // The renderer picks its quality level from a short test before the first frame: weak phones draw cheaper frames.
  // On Android its frames run on the phone's fastest cores.
  runApp(
    App(
      Landscape(
        (await createRenderer())
          ..autoQuality = true
          ..preferFastCores = true,
      ),
    ),
  );
}

/// The renderer for this platform: OpenGL ES on Android, where Flutter GPU draws only on Vulkan, which many phones
/// lack; Flutter GPU on macOS and iOS.
Future<GpuRenderer> createRenderer() {
  if (Platform.isAndroid) {
    return OpenGLRenderer.create(antialias: true);
  }

  return FlutterGpuRenderer.create(antialias: true);
}

/// The scene and its per-frame loop, without widgets, so a test can drive it directly.
class Landscape {
  Landscape(this.renderer) {
    blasts = Blasts.create(camera);
    renderer
      ..shadowMap.enabled = true
      ..shadowMap.type = PCFShadowMap;
    controls
      ..enableDamping = true
      ..maxPolarAngle = math.pi * 0.45;

    sun
      ..castShadow = true
      ..shadow.mapSize.set(2048, 2048)
      ..shadow.bias = -0.0005
      ..shadow.normalBias = 0.08;
    (sun.shadow.camera as OrthographicCamera)
      ..left = -48
      ..right = 48
      ..top = 48
      ..bottom = -48
      ..near = 1
      ..far = 160;
    scene
      ..background = sky()
      ..fog = FogExp2(horizon, 0.016)
      ..add(HemisphereLight(0xdce8ff, 0x6a5a48, 1.1))
      ..add(sun)
      ..add(sun.target)
      ..add(world);
    water
      ..rotation.x = -math.pi / 2
      ..position.set(size / 2, sea, size / 2)
      ..receiveShadow = true;
    // It bleeds from the chest where it is hurt.
    character.onHurt = (lost) => effects.bleed(character.position.clone()..y += 1.2, lost);
    world
      ..add(water)
      ..add(clouds)
      ..add(debris)
      ..add(effects)
      ..add(character);

    for (final critter in critters) {
      world.add(critter);
    }

    raise(1);

    game
      ..input.bind('blast', ['Pointer'])
      ..input.bind('raise', ['KeyR'])
      ..input.bind('restart', ['Enter'])
      ..input.bind('jump', ['Space', 'TouchJump'])
      ..input.bindAxis('forward', negative: ['KeyS', 'ArrowDown'], positive: ['KeyW', 'ArrowUp'], analog: ['JoystickY'])
      ..input.bindAxis('side', negative: ['KeyA', 'ArrowLeft'], positive: ['KeyD', 'ArrowRight'], analog: ['JoystickX'])
      ..everyFrame(frame);
    game
      ..everyFrame(debris.update)
      ..everyFrame(clouds.drift)
      ..everyFrame(effects.update);
  }

  /// Sand, grass, dark grass, rock and snow, by height; then bark, dark and light leaves, dark and light stone.
  static const palette = [
    0x000000,
    0xd8c890,
    0x6aa84f,
    0x4e8a3a,
    0x8a8076,
    0xf2f4f6,
    0x6b4a2a,
    0x3d7a2c,
    0x5b9a3c,
    0x77726c,
    0x9a958e,
  ];

  /// The trees and rocks, in [palette]'s indices.
  static const nature = Nature(trunk: 6, leaves: (7, 8), stone: (9, 10), grass: {2, 3});

  /// The sky's colors at the zenith and at the horizon; the fog and everything below the horizon take the horizon's,
  /// so the landscape's edge melts into it.
  static const zenith = 0x4f86c6;
  static const horizon = 0xc6dcec;

  /// Where the sun shines from, seen from the character, and how far.
  static final Vector3 toSun = Vector3(-3, 5, 2).normalize().multiplyScalar(80);

  /// The landscape's side, in voxels.
  static const size = 128;

  /// The water's surface, in voxels from the bottom: it fills the low sand, and any crater dug below it.
  static const sea = 3.6;

  final GpuRenderer renderer;

  final Scene scene = Scene();

  late final Game game = Game(scene);

  /// The sun, kept above the character so its shadows cover what the camera sees.
  final DirectionalLight sun = DirectionalLight(0xfff4e0, 2.2);

  final PerspectiveCamera camera = PerspectiveCamera(45, 1, 0.1, 500);

  late final OrbitControls controls = OrbitControls(camera, ControlsElement());

  final VoxelWorld world = VoxelWorld(palette: palette)..position.set(-size / 2, 0, -size / 2);

  /// A translucent sheet over the whole landscape at [sea].
  final Mesh water = Mesh(
    PlaneGeometry(size.toDouble(), size.toDouble()),
    MeshStandardMaterial({'color': 0x2f86b8, 'transparent': true, 'opacity': 0.72, 'roughness': 0.2}),
  );

  final Clouds clouds = Clouds(size, math.Random(7));

  final Effects effects = Effects();

  late final VoxelDebris debris = VoxelDebris(world, capacity: 2048);

  late final Character character = Character(world, size.toDouble(), sea: sea);

  /// The creatures that wander the landscape.
  late final List<Critter> critters = [
    for (var k = 0; k < 8; k++) Critter(world, size.toDouble(), math.Random(k), sea: sea),
  ];

  /// The rockets in flight.
  final List<Rocket> rockets = [];

  final Raycaster raycaster = Raycaster();

  /// The blasts' sound, or `null` without an audio context to play it on.
  late final Blasts? blasts;

  // Where the pointer went down, to tell a click from a drag that turns the view.
  Vector2? _down;

  // Whether Play again was asked for since the last frame.
  bool _again = false;

  /// Whether the renderer's test round runs, before play: the character stands still and the player's input does
  /// nothing, as when the game is over.
  bool testing = false;

  /// The sky as an equirectangular gradient: the horizon's color below it, then up to the zenith's.
  static DataTexture sky() {
    const rows = 64;
    final data = Uint8List(rows * 4);
    final high = Color(zenith);

    for (var row = 0; row < rows; row++) {
      // The row's elevation, from -1 straight down to 1 straight up; the sky eases out of the horizon.
      final up = math.max(row / (rows - 1) * 2 - 1, 0.0);
      final color = Color(horizon).lerp(high, math.pow(up, 0.6).toDouble());
      final hex = color.getHex();
      data.setAll(row * 4, [hex >> 16 & 0xff, hex >> 8 & 0xff, hex & 0xff, 255]);
    }

    return DataTexture(data, 1, rows)
      ..mapping = EquirectangularReflectionMapping
      ..magFilter = LinearFilter
      ..minFilter = LinearFilter
      ..colorSpace = SRGBColorSpace
      ..needsUpdate = true;
  }

  /// Raises a fresh landscape from the heightmap of [seed], replacing what is there.
  void raise(int seed) {
    final random = math.Random(seed);
    final waves = [for (var k = 0; k < 6; k++) (random.nextDouble() * 2 * math.pi, 8 + random.nextDouble() * 30)];
    final heights = Uint8List(size * size * 4);
    final colors = Uint8List(size * size * 4);

    for (var z = 0; z < size; z++) {
      for (var x = 0; x < size; x++) {
        var height = 0.5;

        for (final (k, (phase, length)) in waves.indexed) {
          height += 0.16 * math.sin((k.isEven ? x : z) / length + phase) * math.cos((x + z) / (length * 1.7) + k);
        }

        // From 20, so every column has ground (a voxel at least), up to 255.
        final level = (20 + height.clamp(0.0, 1.0) * 235).round();
        final hex = palette[1 + [70, 125, 165, 200].where((top) => level >= top).length];
        heights[(z * size + x) * 4] = level;
        colors.setRange((z * size + x) * 4, (z * size + x) * 4 + 3, [hex >> 16 & 0xff, hex >> 8 & 0xff, hex & 0xff]);
      }
    }

    for (var x = 0; x < size; x++) {
      for (var z = 0; z < size; z++) {
        for (var y = 0; y < 48; y++) {
          world.setVoxel(x, y, z, 0);
        }
      }
    }

    world.addHeightmap(heights, size, maxHeight: 24, colors: colors);
    nature.plant(world, size, random, cx: size ~/ 2, cz: size ~/ 2);
    world.update();
    shade();

    // The character stands in the middle, with the camera behind it, above and looking down.
    character.place(size / 2 + 0.5, size / 2 + 0.5);
    scatter(random);
    world.updateMatrixWorld();
    controls.target.copy(_head());
    camera.position.copy(controls.target).add(Vector3(0, 10, 16));
    controls.update();
  }

  /// Puts the creatures on grass, each at a spot [random] picks within 24 columns of the middle, but not within 4 of
  /// the character.
  void scatter(math.Random random) {
    // Up to 100 tries each, so a landscape without grass near the middle still gets them, wherever the last try was.
    for (final critter in critters) {
      for (var k = 0; k < 100; k++) {
        final x = size / 2 - 24 + random.nextInt(48) + 0.5;
        final z = size / 2 - 24 + random.nextInt(48) + 0.5;

        if (Vector2(x, z).distanceTo(Vector2(size / 2, size / 2)) < 4) {
          continue;
        }

        critter.place(x, z);

        if (nature.grass.contains(world.getVoxel(x.floor(), critter.position.y.round() - 1, z.floor()))) {
          break;
        }
      }
    }
  }

  /// Asks to start the game again after it is over, as Enter does: the next frame raises a fresh landscape, with the
  /// character whole in its middle.
  void playAgain() {
    _again = true;
  }

  /// Lets the landscape's chunks cast and take shadows.
  void shade() {
    for (final chunk in world.children.whereType<Mesh>()) {
      chunk
        ..castShadow = true
        ..receiveShadow = true;
    }
  }

  /// Where the camera looks: the character's head, in world space.
  Vector3 _head() {
    return world.localToWorld(character.position.clone().add(Vector3(0, 1.8, 0)));
  }

  /// The voxel where [pointer] (normalized device coordinates) meets the ground, if it does.
  VoxelHit? point(Vector2 pointer) {
    world.updateMatrixWorld();
    raycaster.setFromCamera(pointer, camera);
    return world.pick(raycaster.ray);
  }

  /// Turns the character to face where [pointer] meets the ground, if it does, and fires a rocket at it from the
  /// launcher on its back.
  Rocket? launch(Vector2 pointer) {
    final hit = point(pointer);

    if (hit == null) {
      return null;
    }

    final target = aim(hit.x, hit.y, hit.z, hit.normal);
    character.body.rotation.y = facing(character.position, target);

    final rocket = Rocket(world, character.muzzle(), character.barrel, target);
    rockets.add(rocket);
    world.add(rocket);
    blasts?.whoosh(rocket);
    return rocket;
  }

  /// Blows a crater where [pointer] meets the ground, at once, if it does, and returns how many voxels flew.
  int blast(Vector2 pointer) {
    final hit = point(pointer);

    if (hit == null) {
      return 0;
    }

    return explode(Vector3(hit.x + 0.5, hit.y + 0.5, hit.z + 0.5));
  }

  /// Blows a crater around [center], in the world's coordinates, and returns how many voxels flew.
  int explode(Vector3 center) {
    final removed = world.removeSphere(center, 6);

    // The bottom layer is bedrock: it stays, so no crater opens onto the sky below.
    for (final voxel in removed.where((voxel) => voxel.y == 0)) {
      world.setVoxel(voxel.x, 0, voxel.z, voxel.value);
    }

    removed.removeWhere((voxel) => voxel.y == 0);
    debris.spawn(removed, center, speed: 14);

    // The blast hurts the character, the more the nearer its chest is.
    character.hurt(Character.blastDamage(center.distanceTo(character.position.clone()..y += 1)));

    for (final critter in critters) {
      critter.blast(center);
    }

    effects.blast(center, removed.length, world.localToWorld(center.clone()).distanceTo(camera.position));
    blasts?.play(game, world, center, removed.length);
    return removed.length;
  }

  /// One frame of [delta] seconds: the character walks where the keys point it, seen from the camera, and the camera
  /// follows; a click throws a rocket and rockets fly, KeyR raises a new landscape, changed chunks rebuild within 4 ms,
  /// the view damps.
  void frame(double delta) {
    final input = game.input;

    // Once its health is gone the game is over: the character neither walks, jumps nor fires until it starts again.
    final over = character.dead;
    final still = over || testing;

    // Starting again waits for a frame, which still counts as over, so the click or key that asked for it does nothing
    // else.
    if (over && (_again || input.wasPressed('restart'))) {
      _again = false;
      raise(DateTime.now().millisecondsSinceEpoch);
    }

    // Forward is where the camera looks, along the ground.
    final ahead = controls.target.clone().sub(camera.position)
      ..y = 0
      ..normalize();
    final right = Vector3(-ahead.z, 0, ahead.x);
    final walk = Vector2(
      ahead.x * input.axis('forward') + right.x * input.axis('side'),
      ahead.z * input.axis('forward') + right.z * input.axis('side'),
    );

    if (walk.length() > 1) {
      walk.normalize();
    }

    if (still) {
      walk.setScalar(0);
    }

    character.step(delta, walk, !still && input.isDown('jump'));

    for (final critter in critters) {
      critter.step(delta);
    }

    // The camera moves along with the character, keeping its angle and distance.
    final moved = _head().sub(controls.target);
    controls.target.add(moved);
    camera.position.add(moved);

    if (input.wasPressed('blast')) {
      _down = input.pointer?.clone();
    }

    if (!still && input.wasReleased('blast')) {
      final pointer = input.pointer;

      // A click: released close to where it went down (a drag turns the view instead).
      if (pointer != null && _down != null && pointer.distanceTo(_down!) < 0.02) {
        launch(pointer);
      }
    }

    // Rockets fly on; one that runs into the ground bursts there.
    world.updateMatrixWorld();

    for (final rocket in rockets.toList()) {
      final hit = rocket.fly(delta);

      if (hit != null) {
        explode(hit);
      }

      if (hit == null) {
        effects.trail(rocket.position, rocket.velocity);
      }

      if (hit != null || rocket.lost) {
        blasts?.hush(rocket);
        rockets.remove(rocket);
        world.remove(rocket);
      }
    }

    if (!testing && input.wasPressed('raise')) {
      raise(DateTime.now().millisecondsSinceEpoch);
    }

    // Chunks rebuilt this frame are new meshes: they cast and take the sun's shadows like the rest.
    if (world.update(budget: const Duration(milliseconds: 4)) > 0) {
      shade();
    }

    // The sun follows the character, so its shadow map stays on what is in view.
    sun.target.position.copy(world.localToWorld(character.position.clone()));
    sun.position.copy(sun.target.position).add(toSun);
    controls.update();
    effects.jolt(camera);
  }

  void dispose() {
    controls.dispose();
    world.dispose();
    debris.dispose();
    renderer.dispose();
  }
}

class App extends StatefulWidget {
  const App(this.landscape, {super.key});

  final Landscape landscape;

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  Landscape get landscape {
    return widget.landscape;
  }

  @override
  void initState() {
    super.initState();
    landscape.testing = landscape.renderer.autoQuality;
  }

  @override
  void dispose() {
    landscape.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The touch controls lie above the view, outside its pointer and orbit listeners, so a touch on them neither
    // turns the camera nor fires; they go while the Game Over screen shows.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Stack(
        children: [
          Positioned.fill(
            child: KeyboardInput(
              input: landscape.game.input,
              child: PointerInput(
                input: landscape.game.input,
                child: OrbitControlsListener(
                  controls: landscape.controls,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: EntView(
                          renderer: landscape.renderer,
                          scene: landscape.scene,
                          camera: landscape.camera,
                          onFrame: landscape.game.frame,
                          cover: const Loading(),
                          onQualityChosen: (_) => setState(() => landscape.testing = false),
                        ),
                      ),
                      if (!landscape.testing)
                        Positioned(
                          left: 0,
                          top: 0,
                          child: SafeArea(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: HealthBar(landscape.character.health),
                            ),
                          ),
                        ),
                      ValueListenableBuilder<double>(
                        valueListenable: landscape.character.health,
                        builder: (context, health, _) {
                          if (health > 0) {
                            return const SizedBox.shrink();
                          }

                          return Positioned.fill(
                            child: GameOver(onRestart: landscape.playAgain, onExit: quitter()),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (touch && !landscape.testing)
            ValueListenableBuilder<double>(
              valueListenable: landscape.character.health,
              builder: (context, health, _) {
                if (health <= 0) {
                  return const SizedBox.shrink();
                }

                return Positioned.fill(child: TouchControls(landscape.game.input));
              },
            ),
        ],
      ),
    );
  }
}
