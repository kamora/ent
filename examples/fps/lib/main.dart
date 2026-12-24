// A first-person walk through an industrial yard laid out from the PSX Industrial Environment Asset Pack (godgoldfear,
// CC BY 4.0): a click captures the mouse to look around, W, A, S, D or the arrows walk, Shift runs, Space jumps, and
// Escape gives the mouse back. Warehouses, walls, containers and crates stop the walker; it climbs onto what it can
// jump onto. Under an overcast sky, in a haze, with the sun's shadows.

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
import 'yard.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(App(await Level.load(await FlutterGpuRenderer.create(antialias: true)), Mouse()));
}

/// The scene and its per-frame loop, without widgets, so a test can drive it directly.
class Level {
  Level(this.renderer, Object3D kit) : yard = Yard(kit) {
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
      ..add(yard);
    collision = Collision(yard);
    player = Player(collision, camera)..place(Vector3(0, 0, 30), 0);

    game
      ..input.bind('jump', ['Space'])
      ..input.bind('run', ['ShiftLeft', 'ShiftRight'])
      ..input.bind('letGo', ['Escape'])
      ..input.bindAxis('forward', negative: ['KeyS', 'ArrowDown'], positive: ['KeyW', 'ArrowUp'])
      ..input.bindAxis('side', negative: ['KeyA', 'ArrowLeft'], positive: ['KeyD', 'ArrowRight'])
      ..everyFrame(frame);
  }

  /// Reads the pack from the app's assets and lays the yard out from it.
  static Future<Level> load(GpuRenderer renderer) async {
    FlutterPlatform.install();
    final data = await rootBundle.load('assets/Industrial_exterior_v2.glb');
    final bytes = Uint8List.fromList(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
    return Level(renderer, (await GLTFLoader().parseAsync(bytes.buffer, 'assets/')).scene!);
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

  /// One frame of [delta] seconds: the player walks where the keys point it.
  void frame(double delta) {
    final input = game.input;

    if (input.wasPressed('letGo')) {
      onLetGo?.call();
    }

    if (!playing) {
      player.step(delta, 0, 0);
      return;
    }

    player.step(
      delta,
      input.axis('forward'),
      input.axis('side'),
      jump: input.isDown('jump'),
      running: input.isDown('run'),
    );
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
