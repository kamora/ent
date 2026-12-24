// A first-person walk through an industrial yard laid out from the PSX Industrial Environment Asset Pack, pistol in hand
// (the assets and their licences are in the README): a click captures the mouse to look around, W, A, S, D or the
// arrows walk, Shift runs, Space jumps, a click fires, and Escape gives the mouse back. Warehouses, walls, containers
// and crates stop the walker; it climbs onto what it can jump onto. A shot kicks, flashes and throws out a shell, and
// marks what it hits with a puff of dust. Under an overcast sky, in a haze, with the sun's shadows.

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui show Color;

import 'package:ent_flutter/ent_flutter.dart';
import 'package:ent_renderer/ent_renderer.dart' show GpuRenderer;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart' hide Color, Texture;

import 'collision.dart';
import 'mouse.dart';
import 'player.dart';
import 'shots.dart';
import 'weapon.dart';
import 'yard.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(App(await Level.load(await FlutterGpuRenderer.create(antialias: true)), Mouse()));
}

/// The scene and its per-frame loop, without widgets, so a test can drive it directly.
class Level {
  Level(this.renderer, Object3D kit, GLTF arms, Object3D pistol) : yard = Yard(kit) {
    renderer
      ..shadowMap.enabled = true
      ..shadowMap.type = PCFShadowMap;
    sun
      ..castShadow = true
      ..shadow.mapSize.set(4096, 4096)
      ..shadow.bias = -0.0004
      ..shadow.normalBias = 0.04
      ..position.set(-40, 70, 30)
      ..target.position.set(0, 0, 0);
    (sun.shadow.camera as OrthographicCamera)
      ..left = -60
      ..right = 60
      ..top = 60
      ..bottom = -60
      ..near = 1
      ..far = 200;
    scene
      ..background = sky()
      ..fog = FogExp2(haze, 0.018)
      ..add(HemisphereLight(0xc8d0d8, 0x4a4438, 1.4))
      ..add(sun)
      ..add(sun.target)
      ..add(yard)
      ..add(impacts)
      ..add(camera);
    collision = Collision(yard);
    player = Player(collision, camera)..place(Vector3(0, 0, 30), 0);
    weapon = Weapon(camera, arms.scene!, arms.animations, pistol, scene);
    sounds = Sounds.create(camera);

    game
      ..input.bind('jump', ['Space'])
      ..input.bind('run', ['ShiftLeft', 'ShiftRight'])
      ..input.bind('letGo', ['Escape'])
      ..input.bind('fire', ['Pointer'])
      ..input.bindAxis('forward', negative: ['KeyS', 'ArrowDown'], positive: ['KeyW', 'ArrowUp'])
      ..input.bindAxis('side', negative: ['KeyA', 'ArrowLeft'], positive: ['KeyD', 'ArrowRight'])
      ..everyFrame(frame);
  }

  /// Reads the yard's pack, the arms and the pistol from the app's assets, and lays the yard out.
  static Future<Level> load(GpuRenderer renderer) async {
    FlutterPlatform.install();

    Future<GLTF> read(String name) async {
      final data = await rootBundle.load('assets/$name');
      final bytes = Uint8List.fromList(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
      return GLTFLoader().parseAsync(bytes.buffer, 'assets/');
    }

    return Level(
      renderer,
      (await read('Industrial_exterior_v2.glb')).scene!,
      await read('arms.glb'),
      (await read('pistol.glb')).scene!,
    );
  }

  /// The overcast sky's colors overhead and at the horizon; the haze takes the horizon's, so the asphalt fades into it.
  static const overhead = 0x8e979c;
  static const haze = 0xb4b8b2;

  final GpuRenderer renderer;

  final Scene scene = Scene();

  late final Game game = Game(scene);

  final DirectionalLight sun = DirectionalLight(0xfff0dc, 1.6);

  final PerspectiveCamera camera = PerspectiveCamera(70, 1, 0.05, 400);

  final Yard yard;

  late final Collision collision;

  late final Player player;

  late final Weapon weapon;

  final Impacts impacts = Impacts();

  /// The shots' sounds, or `null` without an output device.
  late final Sounds? sounds;

  final Raycaster raycaster = Raycaster();

  /// Whether the player's keys walk it: only while the mouse is captured, as in a game.
  bool playing = false;

  /// Hears Escape, which gives the mouse back.
  void Function()? onLetGo;

  /// The sky as an equirectangular gradient: the haze below the horizon, then up to [overhead].
  static DataTexture sky() {
    const rows = 64;
    final data = Uint8List(rows * 4);

    for (var row = 0; row < rows; row++) {
      // The row's elevation, from -1 straight down to 1 straight up; below the horizon it is all haze.
      final hex = Color(haze)
          .lerp(Color(overhead), math.pow(math.max(row / (rows - 1) * 2 - 1, 0.0), 0.5).toDouble())
          .getHex();
      data.setAll(row * 4, [hex >> 16 & 0xff, hex >> 8 & 0xff, hex & 0xff, 255]);
    }

    return DataTexture(data, 1, rows)
      ..mapping = EquirectangularReflectionMapping
      ..magFilter = LinearFilter
      ..minFilter = LinearFilter
      ..colorSpace = SRGBColorSpace
      ..needsUpdate = true;
  }

  /// Fires a shot straight ahead, where the crosshair is: the pistol kicks the view up a little, and what the shot
  /// hits is marked. Returns where it hit, if it hit anything within 200 metres.
  Vector3? shoot() {
    weapon.shoot();
    sounds?.fire(game);
    camera.updateMatrixWorld(true);
    raycaster
      ..far = 200
      ..setFromCamera(Vector2(0, 0), camera);
    final hits = raycaster.intersectObject(yard);
    player.look(0, -14);

    if (hits.isEmpty) {
      return null;
    }

    final hit = hits.first;
    final normal = (hit.face?.normal.clone() ?? Vector3(0, 1, 0))..transformDirection(hit.object.matrixWorld);

    // Faces are drawn from both sides: the mark goes on the side the shot came from.
    if (normal.dot(raycaster.ray.direction) > 0) {
      normal.negate();
    }

    impacts.hit(hit.point, normal);
    sounds?.strike(game, scene, hit.point);
    return hit.point;
  }

  /// One frame of [delta] seconds: the player walks where the keys point it and fires on a click; the arms, shots'
  /// shells and dust move on.
  void frame(double delta) {
    final input = game.input;

    if (input.wasPressed('letGo')) {
      onLetGo?.call();
    }

    if (!playing) {
      player.step(delta, 0, 0);
    }

    if (playing) {
      player.step(
        delta,
        input.axis('forward'),
        input.axis('side'),
        jump: input.isDown('jump'),
        running: input.isDown('run'),
      );
    }

    // The click that captures the mouse does not fire: only one made while playing.
    if (playing && input.wasPressed('fire')) {
      shoot();
    }

    weapon.update(delta);
    impacts.update(delta);
  }

  void dispose() {
    renderer.dispose();
  }
}

class App extends StatefulWidget {
  const App(this.level, this.mouse, {super.key});

  final Level level;

  final Mouse mouse;

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  Level get level => widget.level;

  Mouse get mouse => widget.mouse;

  @override
  void initState() {
    super.initState();
    level.onLetGo = mouse.release;
    mouse
      ..onMove = level.player.look
      ..captured.addListener(() => level.playing = mouse.captured.value);
  }

  @override
  void dispose() {
    mouse.dispose();
    level.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // A click captures the mouse; Escape gives it back (Level.onLetGo).
    return Directionality(
      textDirection: TextDirection.ltr,
      child: KeyboardInput(
        input: level.game.input,
        child: PointerInput(
          input: level.game.input,
          child: GestureDetector(
            onTapDown: (_) => mouse.capture(),
            child: Stack(
              children: [
                Positioned.fill(
                  child: EntView(
                    renderer: level.renderer,
                    scene: level.scene,
                    camera: level.camera,
                    onFrame: level.game.frame,
                  ),
                ),
                ValueListenableBuilder<bool>(
                  valueListenable: mouse.captured,
                  builder: (context, captured, _) {
                    if (captured) {
                      return const Center(child: _Crosshair());
                    }

                    return const Center(child: _Hint());
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A small dot in the middle of the view.
class _Crosshair extends StatelessWidget {
  const _Crosshair();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 4,
      height: 4,
      decoration: const BoxDecoration(color: ui.Color(0xe0ffffff), shape: BoxShape.circle),
    );
  }
}

/// What to do before the mouse is captured.
class _Hint extends StatelessWidget {
  const _Hint();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      decoration: BoxDecoration(color: const ui.Color(0xa0101410), borderRadius: BorderRadius.circular(8)),
      child: const Text(
        'Click to look around\nW A S D to walk, Shift to run, Space to jump, Esc to let go',
        textAlign: TextAlign.center,
        style: TextStyle(color: ui.Color(0xffe8e4d8), fontSize: 15, height: 1.5),
      ),
    );
  }
}
