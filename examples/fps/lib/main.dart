// A first-person shooter in an industrial yard laid out from the PSX Industrial Environment Asset Pack, a revolver in
// hand (the assets and their licences are in the README): it starts paused, and Escape plays and pauses again; the
// mouse looks around, W, A, S, D or the arrows walk, Shift runs, Space jumps, a click fires, R reloads, ~ shows or
// hides the help, and Command-Q quits. Warehouses, walls, containers and crates stop the walker; it climbs onto what it
// can jump onto. A shot kicks and flashes, and marks what it hits with a puff of dust. Wrappers, dolls, a scissorman
// and a zombie roam the yard; one that sees or hears the player comes at them and strikes, and one revolver round
// brings it down. Under a cloudy sky with a low sun, in a thick mist, with the sun's shadows, and crying and moaning
// far off.

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui show AppExitType, Color, Path;

import 'package:ent_flutter/ent_flutter.dart';
import 'package:ent_renderer/ent_renderer.dart' show GpuRenderer;
import 'package:flutter/services.dart' show ServicesBinding, rootBundle;
import 'package:flutter/widgets.dart' hide Color, Texture;

import 'collision.dart';
import 'enemy.dart';
import 'mouse.dart';
import 'player.dart';
import 'shots.dart';
import 'steps.dart';
import 'weapon.dart';
import 'yard.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(App(await Level.load(await FlutterGpuRenderer.create(antialias: true)), Mouse()));
}

/// The scene and its per-frame loop, without widgets, so a test can drive it directly.
class Level {
  Level(
    this.renderer,
    Object3D kit,
    GLTF revolver,
    GLTF wrapper,
    GLTF doll,
    GLTF scissorman,
    GLTF zombie,
    Texture sky,
    List<(Uint8List, double)> this.ambience,
    List<Uint8List> this.clips,
  ) : yard = Yard(kit) {
    renderer
      ..shadowMap.enabled = true
      ..shadowMap.type = PCFShadowMap;
    // The sun where the sky has it: about 24° up, toward +z (its place in the panorama, a quarter of the way round).
    sun
      ..castShadow = true
      ..shadow.mapSize.set(4096, 4096)
      ..shadow.bias = -0.0004
      ..shadow.normalBias = 0.04
      ..position.copy(Vector3(0.02, 0.41, 0.91).normalize().multiplyScalar(85))
      ..target.position.set(0, 0, 0);
    (sun.shadow.camera as OrthographicCamera)
      ..left = -60
      ..right = 60
      ..top = 60
      ..bottom = -60
      ..near = 1
      ..far = 200;
    scene
      ..background = (sky
        ..mapping = EquirectangularReflectionMapping
        ..colorSpace = SRGBColorSpace)
      ..fog = FogExp2(haze, mist)
      ..add(HemisphereLight(0xc8d0d8, 0x4a4438, 1.4))
      ..add(sun)
      ..add(sun.target)
      ..add(yard)
      ..add(impacts)
      ..add(veil)
      ..add(camera);
    collision = Collision(yard);
    player = Player(collision, camera)..place(Vector3(0, 0, 30), 0);
    weapon = Weapon(camera, revolver, scene);
    sounds = Sounds.create(camera);

    // Four wrappers about the yard, each facing away from the gate.
    enemies = [
      for (final (x, z, facing) in [
        (-26.0, 20.0, math.pi),
        (-20.0, -28.0, 0.5),
        (-4.0, -32.0, 0.0),
        (24.0, 20.0, -1.2),
      ])
        Enemy(collision, wrapper.scene!, wrapper.animations, Vector3(x, 0, z), facing),

      // Two dolls in quiet corners, out of sight of the start.
      for (final (x, z, facing) in [(-20.0, -10.0, 2.4), (24.0, -32.0, -0.6)])
        Enemy(collision, doll.scene!, doll.animations, Vector3(x, 0, z), facing, kind: Kind.doll),

      // A scissorman on the open west side: the pack's model is 9.9 units tall, its feet 6.76 below its origin, facing
      // +x; here it stands 2.5 metres tall on the ground, facing +z as the others do.
      Enemy(
        collision,
        scissorman.scene!
          ..scale.setScalar(2.5 / 9.9)
          ..position.y = 6.76 * 2.5 / 9.9
          ..rotation.y = -math.pi / 2,
        scissorman.animations,
        Vector3(-24, 0, 4),
        0,
        kind: Kind.scissorman,
      ),

      // Zombies, 1.3 times the pack's size, about 1.7 metres: behind the east warehouses, inside the east warehouse
      // that stands open and the shed, in the south-east corner and in the yard's north-west, none in sight of the
      // start.
      for (final (x, z, facing) in [
        (52.0, -60.0, 0.0),
        (42.0, 7.0, -1.6),
        (-27.0, -30.0, 0.0),
        (60.0, 38.0, 3.0),
        (-20.0, -36.0, 0.8),
      ])
        Enemy(
          collision,
          zombie.scene!..scale.setScalar(1.3),
          zombie.animations,
          Vector3(x, 0, z),
          facing,
          kind: Kind.zombie,
        ),
    ];

    for (final enemy in enemies) {
      scene.add(enemy.holder);
    }

    game
      ..input.bind('jump', ['Space'])
      ..input.bind('run', ['ShiftLeft', 'ShiftRight'])
      ..input.bind('pause', ['Escape'])
      ..input.bind('help', ['Backquote'])
      ..input.bind('fire', ['Pointer'])
      ..input.bind('reload', ['KeyR'])
      ..input.bind('quit', ['KeyQ'])
      ..input.bind('command', ['MetaLeft', 'MetaRight'])
      ..input.bindAxis('forward', negative: ['KeyS', 'ArrowDown'], positive: ['KeyW', 'ArrowUp'])
      ..input.bindAxis('side', negative: ['KeyA', 'ArrowLeft'], positive: ['KeyD', 'ArrowRight'])
      ..everyFrame(frame);
  }

  /// Reads the yard's pack, the arms with their revolver and the creatures from the app's assets, and lays the yard
  /// out.
  static Future<Level> load(GpuRenderer renderer) async {
    FlutterPlatform.install();

    Future<GLTF> read(String name) async {
      final data = await rootBundle.load('assets/$name');
      final bytes = Uint8List.fromList(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
      return GLTFLoader().parseAsync(bytes.buffer, 'assets/');
    }

    final level = Level(
      renderer,
      (await read('Industrial_exterior_v2.glb')).scene!,
      await read('revolver.glb'),
      await read('wrapper.glb'),
      await read('doll.glb'),
      await read('scissorman.glb'),
      await read('zombie.glb'),
      await TextureLoader().loadAsync('assets/sky.png'),
      [for (final (name, length) in tracks) ((await rootBundle.load('assets/$name.mp3')).buffer.asUint8List(), length)],
      [for (final name in startles) (await rootBundle.load('assets/$name.mp3')).buffer.asUint8List()],
    );

    if (level.sounds case final sounds?) {
      await sounds.body(
        (await rootBundle.load('assets/footsteps_walking.mp3')).buffer.asUint8List(),
        (await rootBundle.load('assets/footsteps_running.mp3')).buffer.asUint8List(),
        (await rootBundle.load('assets/breathing_slow.mp3')).buffer.asUint8List(),
        (await rootBundle.load('assets/breathing_fast.mp3')).buffer.asUint8List(),
      );

      for (final name in [
        'player_hurt',
        'player_heartbeat',
        for (final recording in {
          for (final enemy in level.enemies) ...[...enemy.kind.voices.values, ?enemy.kind.footsteps?.$1],
        })
          recording,
      ]) {
        sounds.voices[name] = await sounds.decode((await rootBundle.load('assets/$name.mp3')).buffer.asUint8List());
      }

      level._listen(sounds);
    }

    return level;
  }

  /// Gives the player and each creature their footsteps: the player's on the camera, quietly; a creature's from where
  /// it walks, heard from some way off. The player breathes too, cries out when hurt, and hears their heart once
  /// wounded; a creature with a voice calls out from where it is as it starts a mood that has one, cutting off what it
  /// was still saying.
  void _listen(Sounds sounds) {
    steps = Steps(player.body, Sound(sounds.listener)..setVolume(0.35), sounds.walking, sounds.running, hurry: 5.2);
    breathing = Breathing(Sound(sounds.listener)..setVolume(0.3), sounds.breath, sounds.panting);
    heartbeat = Heartbeat(Sound(sounds.listener), sounds.voices['player_heartbeat']!);
    hurt = Sound(sounds.listener)..setBuffer(sounds.voices['player_hurt']!);
    camera
      ..add(steps!.sound)
      ..add(breathing!.sound)
      ..add(heartbeat!.sound)
      ..add(hurt!);

    for (final enemy in enemies) {
      final sound = PositionalSound(sounds.listener)
        ..setRefDistance(2)
        ..setVolume(0.9);
      enemy.holder.add(sound);
      if (enemy.kind.footsteps case (final name, final pace)) {
        final own = sounds.voices[name]!;
        enemySteps.add(Steps(enemy.body, sound, own, own, hurry: 3, walkPace: pace, runPace: pace));
      } else {
        enemySteps.add(Steps(enemy.body, sound, sounds.walking, sounds.running, hurry: 3));
      }

      if (enemy.kind.voices.isEmpty) {
        continue;
      }

      final voice = PositionalSound(sounds.listener)
        ..setRefDistance(3)
        ..setVolume(1);
      enemy.holder.add(voice);
      enemy.onMood = (mood) {
        if (enemy.kind.voices[mood] case final name?) {
          if (voice.isPlaying) {
            voice.stop();
          }

          voice
            ..setBuffer(sounds.voices[name]!)
            ..play();
        }
      };
    }
  }

  /// The ambience, crying and moaning, its two tracks and how many seconds each lasts, until the game first plays: from
  /// then on they play one after the other under everything.
  List<(Uint8List, double)>? ambience;

  /// The ambience's tracks in assets/, and how many seconds each lasts as decoded.
  static const tracks = [('crying_moaning_ambience_2', 64.512), ('crying_moaning_ambience_3', 39.253)];

  /// A yell, glass tapping, a metal screech and a child's laughs, until the game first plays: from then on one of them
  /// sounds now and again, between ten seconds and two minutes apart, a little louder than the ambience.
  List<Uint8List>? clips;
  static const startles = [
    'distant_yell_echo_and_reverb_2',
    'glass_random_tapping',
    'screech_metalic_dragging_3',
    'child_laugh',
    'child_laugh_6',
    'child_laugh_7',
  ];
  static const sometimes = (10.0, 120.0);
  static const startling = 0.6;

  /// How loud the ambience plays, under the shots, and over how many seconds one track fades into the next.
  static const loudness = 0.4;
  static const fade = 4.0;

  /// The haze: the sky's color at the horizon, so the asphalt fades into it.
  static const haze = 0xcfccc3;

  /// The mist: how thick it lies over the yard, and how much of the sky it still hides straight overhead.
  static const mist = 0.045;
  static const overhead = 0.55;

  /// The mist over the sky, which the fog does not reach: a sphere round the player in the haze's color, as thick as
  /// the mist at the horizon and below it, thinning to [overhead] straight up. It is drawn behind everything nearer.
  final Mesh veil = Mesh(
    SphereGeometry(150, 48, 24),
    MeshBasicMaterial({
      'color': haze,
      'map': _thinning(),
      'transparent': true,
      'depthWrite': false,
      'fog': false,
      'side': BackSide,
    }),
  );

  // The veil's thickness from straight down (the first row) to straight up, in its alpha.
  static DataTexture _thinning() {
    const rows = 64;
    final data = Uint8List(rows * 4);

    for (var row = 0; row < rows; row++) {
      final height = math.max(row / (rows - 1) * 2 - 1, 0.0);
      final alpha = 1 - (1 - overhead) * math.pow(height, 0.6);
      data.setAll(row * 4, [255, 255, 255, (alpha * 255).round()]);
    }

    return DataTexture(data, 1, rows)
      ..magFilter = LinearFilter
      ..minFilter = LinearFilter
      ..needsUpdate = true;
  }

  final GpuRenderer renderer;

  final Scene scene = Scene();

  late final Game game = Game(scene);

  final DirectionalLight sun = DirectionalLight(0xfff0dc, 1.6);

  final PerspectiveCamera camera = PerspectiveCamera(70, 1, 0.05, 400);

  final Yard yard;

  late final Collision collision;

  late final Player player;

  late final Weapon weapon;

  late final List<Enemy> enemies;

  /// The player's health, from 100 down; at 0 they are dead until [restart].
  final ValueNotifier<double> health = ValueNotifier(100);

  /// The gun in hand's rounds and spare rounds, for the HUD.
  final ValueNotifier<(int, int)> ammunition = ValueNotifier((0, 0));

  /// How much it hurts just now, from 1 just after a bite to 0, for the red at the edges of the view.
  final ValueNotifier<double> pain = ValueNotifier(0);

  final Impacts impacts = Impacts();

  /// The player's footsteps and each creature's, in the order of [enemies]; none without an output device.
  Steps? steps;
  final List<Steps> enemySteps = [];

  /// The player's breathing; none without an output device.
  Breathing? breathing;

  /// The player's heartbeat once wounded, and their cry when a lunge lands; none without an output device.
  Heartbeat? heartbeat;
  Sound? hurt;

  /// The shots' sounds, or `null` without an output device.
  late final Sounds? sounds;

  final Raycaster raycaster = Raycaster();

  /// Whether the player's keys walk it: only while the mouse is captured, as in a game. Until then, alive, the whole
  /// yard waits: the game starts paused, and Escape pauses it again.
  bool playing = false;

  /// Whether the help is shown: the ~ key turns it on and off.
  final ValueNotifier<bool> help = ValueNotifier(false);

  /// Hears Escape, which pauses the game or plays it again.
  void Function()? onPause;

  /// Hears Command-Q, which quits.
  void Function()? onQuit;

  /// Fires a shot straight ahead, where the crosshair is, if the gun in hand is ready and loaded (an empty one clicks
  /// and starts reloading): the gun kicks the view up a little, every creature within 45 metres hears it, and what the
  /// shot hits is marked. Returns where it hit, if it fired and hit anything within 200 metres.
  Vector3? shoot() {
    final empty = weapon.ready && weapon.loaded == 0;

    if (!weapon.shoot()) {
      if (empty) {
        sounds?.click(game);
      }

      return null;
    }

    sounds?.fire(game, Weapon.loudness);

    for (final enemy in enemies) {
      if (enemy.body.position.distanceTo(player.position) < 45) {
        enemy.alert();
      }
    }

    camera.updateMatrixWorld(true);
    raycaster
      ..far = 200
      ..setFromCamera(Vector2(0, 0), camera);
    final hits = raycaster.intersectObject(yard);

    // The kick comes after the shot has left, along where the crosshair was.
    player.look(0, -14 * Weapon.recoil);

    // The nearest creature in the line of fire, if nothing of the yard stands before it, and what the part hit is
    // worth.
    Enemy? struck;
    var nearest = hits.isEmpty ? 200.0 : hits.first.distance;
    var damage = 0;

    for (final enemy in enemies) {
      if (enemy.meets(raycaster.ray) case (final along, final worth) when along < nearest) {
        nearest = along;
        struck = enemy;
        damage = worth;
      }
    }

    if (struck != null) {
      final point = raycaster.ray.at(nearest, Vector3());
      struck.hit(damage);
      final back = raycaster.ray.direction.clone().negate();
      if (struck.kind.sparks) {
        impacts.sparks(point, back);
      } else {
        impacts.splash(point, back);
      }

      sounds?.strike(game, scene, point);
      return point;
    }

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

  /// Whether a clear line runs from [from] to [to], through nothing of the yard.
  bool clear(Vector3 from, Vector3 to) {
    final way = to.clone().sub(from);
    raycaster
      ..set(from, way.clone().normalize())
      ..far = way.length();
    return raycaster.intersectObject(yard).isEmpty;
  }

  /// A creature's lunge landed: it takes [Enemy.damage] of the player's health, and they cry out.
  void bitten() {
    if (health.value <= 0) {
      return;
    }

    health.value = math.max(0, health.value - Enemy.damage);
    pain.value = 1;
    if (hurt case final hurt?) {
      if (hurt.isPlaying) {
        hurt.stop();
      }

      hurt.play();
    }
  }

  /// Starts again: the player whole at the start, the creatures back where they stood.
  void restart() {
    health.value = 100;
    pain.value = 0;
    player.place(Vector3(0, 0, 30), 0);
    weapon.reset();

    for (final enemy in enemies) {
      enemy.reset();
    }
  }

  /// One frame of [delta] seconds: the player walks where the keys point it and fires on a click; the creatures hunt
  /// them; the arms and the shots' dust move on.
  void frame(double delta) {
    final input = game.input;

    if (input.wasPressed('pause')) {
      onPause?.call();
    }

    // The game's keys are its own, so the menu never sees Command-Q: it quits from here.
    if (input.isDown('command') && input.wasPressed('quit')) {
      onQuit?.call();
      return;
    }

    if (input.wasPressed('help')) {
      help.value = !help.value;
    }

    // What the HUD shows of the gun in hand.
    ammunition.value = (weapon.loaded, weapon.spare);

    // The mist over the sky stays round the player.
    veil.position.copy(player.eye);

    // The ambience and the sounds now and again start the first time the game plays, and go on through every pause.
    if (playing && ambience != null) {
      sounds?.ambience(ambience!, loudness, fade);
      sounds?.scatter(clips!, startling, sometimes.$1, sometimes.$2);
      ambience = null;
      clips = null;
    }

    // Footsteps while things move: the player's while playing and alive, the creatures' unless the game is paused.
    steps?.update(on: playing && health.value > 0);
    if (steps case final steps?) {
      breathing?.update(delta, on: playing && health.value > 0, running: steps.speed > steps.hurry);
    }

    heartbeat?.update(delta, on: playing && health.value > 0, wounded: (100 - health.value) / 100);

    for (final (k, steps) in enemySteps.indexed) {
      steps.update(on: (playing || health.value <= 0) && enemies[k].alive);
    }

    // Paused, nothing moves; the dead are not paused, the creatures go on round them.
    if (!playing && health.value > 0) {
      return;
    }

    // The dead stand still until they start again.
    final moving = playing && health.value > 0;

    if (!moving) {
      player.step(delta, 0, 0);
    }

    if (moving) {
      player.step(
        delta,
        input.axis('forward'),
        input.axis('side'),
        jump: input.isDown('jump'),
        running: input.isDown('run'),
      );
    }

    // Only a click made while playing fires.
    if (moving && input.wasPressed('fire')) {
      shoot();
    }

    if (moving && input.wasPressed('reload')) {
      weapon.reload();
    }

    for (final enemy in enemies) {
      enemy.update(delta, player.position, clear, bitten, enemies);
    }

    pain.value = math.max(0, pain.value - delta * 1.5);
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
    level
      ..onPause = _pause
      ..onQuit = () => ServicesBinding.instance.exitApplication(ui.AppExitType.required);
    mouse
      ..onMove = level.player.look
      ..captured.addListener(() => level.playing = mouse.captured.value);

    // The dead get the mouse back, to press Play again.
    level.health.addListener(() {
      if (level.health.value <= 0) {
        mouse.release();
      }
    });
  }

  /// Escape: playing, it gives the mouse back and pauses; paused, and alive, it captures the mouse and plays again.
  void _pause() {
    if (mouse.captured.value) {
      mouse.release();
      return;
    }

    if (level.health.value > 0) {
      mouse.capture();
    }
  }

  void _again() {
    level.restart();
    mouse.capture();
  }

  @override
  void dispose() {
    mouse.dispose();
    level.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Escape captures the mouse and plays, or gives it back and pauses (Level.onPause).
    return Directionality(
      textDirection: TextDirection.ltr,
      child: DefaultTextStyle(
        style: const TextStyle(fontFamily: 'Handymandi', color: _light),
        child: KeyboardInput(
          input: level.game.input,
          child: PointerInput(
            input: level.game.input,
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
                Positioned.fill(
                  child: IgnorePointer(
                    child: ValueListenableBuilder<double>(
                      valueListenable: level.pain,
                      builder: (context, pain, _) => _Pain(pain),
                    ),
                  ),
                ),
                Positioned(
                  left: 28,
                  bottom: 28,
                  child: ValueListenableBuilder<double>(
                    valueListenable: level.health,
                    builder: (context, health, _) => _Health(health),
                  ),
                ),
                Positioned(
                  right: 28,
                  bottom: 28,
                  child: ValueListenableBuilder<(int, int)>(
                    valueListenable: level.ammunition,
                    builder: (context, ammunition, _) => _Ammunition(ammunition),
                  ),
                ),
                ListenableBuilder(
                  listenable: Listenable.merge([mouse.captured, level.health, level.help]),
                  builder: (context, _) {
                    if (level.health.value <= 0) {
                      return Positioned.fill(child: _Dead(onAgain: _again));
                    }

                    return Positioned.fill(
                      child: Stack(
                        children: [
                          if (mouse.captured.value) const Center(child: _Crosshair()),
                          Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (!mouse.captured.value) const _Paused(),
                                if (!mouse.captured.value && level.help.value) const SizedBox(height: 24),
                                if (level.help.value) const _Help(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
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

/// Over the view while the game waits: "Paused", and how to go on.
class _Paused extends StatelessWidget {
  const _Paused();

  @override
  Widget build(BuildContext context) {
    return const Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Paused', style: TextStyle(fontSize: 72)),
        SizedBox(height: 8),
        Text('Esc to play', style: TextStyle(fontSize: 20)),
      ],
    );
  }
}

/// The keys, shown while ~ has turned the help on.
class _Help extends StatelessWidget {
  const _Help();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(color: const ui.Color(0x50101410), borderRadius: BorderRadius.circular(8)),
      child: const Text(
        'Move the mouse to look around\nW A S D to walk, Shift to run, Space to jump\nClick to fire, R to reload\n'
        'Esc to pause or play, ~ to show or hide this help, ⌘Q to quit',
        style: TextStyle(fontSize: 18, height: 1.5),
      ),
    );
  }
}

/// Red at the edges of the view, as strong as [pain], from 0 to 1.
class _Pain extends StatelessWidget {
  const _Pain(this.pain);

  final double pain;

  @override
  Widget build(BuildContext context) {
    if (pain <= 0) {
      return const SizedBox.shrink();
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          radius: 0.9,
          colors: [const ui.Color(0x00800000), ui.Color.fromARGB((pain * 170).round(), 150, 0, 0)],
          stops: const [0.45, 1],
        ),
      ),
    );
  }
}

/// The HUD's colours: light figures, dimmer outlines, and the dark band across a bullet.
const _plate = ui.Color(0xa0101410);
const _light = ui.Color(0xffe8e4d8);
const _dim = ui.Color(0xffa8a498);

/// The player's health, from 100 down: a bar that shortens and reddens as it falls, straight over the view.
class _Health extends StatelessWidget {
  const _Health(this.health);

  final double health;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: SizedBox(
        width: 260,
        height: 10,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: ui.Color(0x40ffffff)),
            FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: health / 100,
              child: ColoredBox(
                color: ui.Color.lerp(const ui.Color(0xffd23a2a), const ui.Color(0xff8cc04a), health / 100)!,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The gun in hand, straight over the view: a bullet for each round in it, an outline for each empty chamber, and the
/// spare rounds centred under them.
class _Ammunition extends StatelessWidget {
  const _Ammunition(this.ammunition);

  final (int, int) ammunition;

  @override
  Widget build(BuildContext context) {
    final (loaded, spare) = ammunition;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Rounds(loaded: loaded, capacity: Weapon.capacity),
        const SizedBox(height: 6),
        Text(
          '$spare',
          style: TextStyle(
            color: spare == 0 ? const ui.Color(0xffd23a2a) : _light,
            fontSize: 44,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

/// The gun's chambers in a row: a filled bullet for each of the [loaded] rounds, then an outline for each empty one.
class Rounds extends StatelessWidget {
  const Rounds({super.key, required this.loaded, required this.capacity});

  final int loaded;
  final int capacity;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(size: Size(capacity * 24 - 9, 48), painter: _Bullets(loaded, capacity));
  }
}

/// Draws [Rounds]: each bullet 15 by 48, 9 apart, a pointed tip over a case with a rim at its foot.
class _Bullets extends CustomPainter {
  _Bullets(this.loaded, this.capacity);

  final int loaded;
  final int capacity;

  @override
  void paint(Canvas canvas, Size size) {
    final full = Paint()..color = _light;
    final empty = Paint()
      ..color = _dim
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    for (var k = 0; k < capacity; k++) {
      final x = k * 24.0;
      final shape = ui.Path()
        ..moveTo(x + 1.5, 43.5)
        ..lineTo(x + 1.5, 16.5)
        ..quadraticBezierTo(x + 1.5, 3, x + 7.5, 0)
        ..quadraticBezierTo(x + 13.5, 3, x + 13.5, 16.5)
        ..lineTo(x + 13.5, 43.5)
        ..lineTo(x + 15, 43.5)
        ..lineTo(x + 15, 48)
        ..lineTo(x, 48)
        ..lineTo(x, 43.5)
        ..close();
      if (k < loaded) {
        canvas.drawPath(shape, full);
        canvas.drawLine(
          Offset(x + 1.5, 18),
          Offset(x + 13.5, 18),
          Paint()
            ..color = _plate
            ..strokeWidth = 1.5,
        );
      } else {
        canvas.drawPath(shape, empty);
      }
    }
  }

  @override
  bool shouldRepaint(_Bullets old) => old.loaded != loaded || old.capacity != capacity;
}

/// The screen once the player is dead: Play again starts over.
class _Dead extends StatelessWidget {
  const _Dead({required this.onAgain});

  final VoidCallback onAgain;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const ui.Color(0xb0200404),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'You died',
              style: TextStyle(color: ui.Color(0xffe8e4d8), fontSize: 44, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 24),
            GestureDetector(
              onTap: onAgain,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                decoration: BoxDecoration(color: const ui.Color(0xffe8e4d8), borderRadius: BorderRadius.circular(8)),
                child: const Text(
                  'Play again',
                  style: TextStyle(color: ui.Color(0xff201010), fontSize: 17, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
