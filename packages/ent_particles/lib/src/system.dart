part of '../ent_particles.dart';

/// How a system draws each particle.
enum RenderMode {
  /// A square facing the camera.
  billboard,

  /// A square facing the camera while standing upright, turned about world y only.
  verticalBillboard,

  /// A square lying flat in the world's xz plane.
  horizontalBillboard,

  /// The system's geometry, turned about z by the particle's rotation and scaled by its size.
  mesh,
}

/// Which way a particle faces, as Unity's render alignment: the camera's way, the system's, or the world's.
enum Alignment { view, local, world }

/// A burst of [count] particles at [time] seconds into each cycle of the system, repeated [cycles] times [interval]
/// apart (0 cycles: every [interval] for good), each with [probability].
class Burst {
  const Burst({
    this.time = 0,
    this.count = const ConstantValue(1),
    this.cycles = 1,
    this.interval = 0.01,
    this.probability = 1,
  });

  final double time;

  final ValueGenerator count;

  final int cycles;

  final double interval;

  final double probability;
}

/// A particle system: it emits particles from its [shape] over [duration] seconds, at [emissionOverTime] a second and
/// in [emissionBursts], each starting with [startLife], [startSpeed], [startSize], [startRotation] and [startColor]
/// (start values drawn at the system's moment in its duration), moved by gravity and its [behaviors], and draws them
/// through an InstancedMesh child, [mesh], with [material] on the square of a billboard or on [geometry].
///
/// Add it to the scene and call [update] each frame with the frame's seconds and the camera. A local system's
/// particles move with it; a [worldSpace] one leaves its particles where they started.
class ParticleSystem extends Object3D {
  ParticleSystem({
    required this.material,
    BufferGeometry? geometry,
    this.renderMode = RenderMode.billboard,
    this.alignment = Alignment.view,
    this.maxParticles = 1000,
    this.duration = 5,
    this.looping = true,
    this.prewarm = false,
    this.worldSpace = false,
    ValueGenerator? startDelay,
    ValueGenerator? startLife,
    ValueGenerator? startSpeed,
    ValueGenerator? startSize,
    this.startSizeY,
    this.startSizeZ,
    ValueGenerator? startRotation,
    this.startRotationX,
    this.startRotationY,
    this.flipRotation = 0,
    this.maxScreenSize,
    ColorGenerator? startColor,
    ValueGenerator? gravity,
    ValueGenerator? emissionOverTime,
    ValueGenerator? emissionOverDistance,
    List<Burst>? emissionBursts,
    EmitterShape? shape,
    List<Behavior>? behaviors,
    int? seed,
  }) : startDelay = startDelay ?? const ConstantValue(0),
       startLife = startLife ?? const ConstantValue(5),
       startSpeed = startSpeed ?? const ConstantValue(5),
       startSize = startSize ?? const ConstantValue(1),
       startRotation = startRotation ?? const ConstantValue(0),
       startColor = startColor ?? ConstantColor(Vector4(1, 1, 1, 1)),
       gravity = gravity ?? const ConstantValue(0),
       emissionOverTime = emissionOverTime ?? const ConstantValue(10),
       emissionOverDistance = emissionOverDistance ?? const ConstantValue(0),
       emissionBursts = emissionBursts ?? [],
       shape = shape ?? PointEmitter(),
       behaviors = behaviors ?? [],
       _random = math.Random(seed) {
    type = 'ParticleSystem';
    mesh = InstancedMesh(geometry ?? PlaneGeometry(1, 1), material, maxParticles)
      ..count = 0
      ..frustumCulled = false
      ..instanceColor = InstancedBufferAttribute(Float32List(maxParticles * 4), 4);
    if (worldSpace) {
      mesh.matrixWorldAutoUpdate = false;
    }

    add(mesh);
  }

  final Material material;

  final RenderMode renderMode;

  /// Which way a billboard faces, and the space a mesh's turn is in: [Alignment.view] turns a mesh as the camera
  /// is turned, as a billboard is.
  final Alignment alignment;

  final int maxParticles;

  /// Seconds of one cycle; a [looping] system starts the next as one ends, another stops emitting.
  double duration;

  bool looping;

  /// Whether the system starts as if it had already run a whole cycle.
  bool prewarm;

  final bool worldSpace;

  ValueGenerator startDelay;

  ValueGenerator startLife;

  ValueGenerator startSpeed;

  /// The start size; with [startSizeY] and [startSizeZ], the size along x only.
  ValueGenerator startSize;

  ValueGenerator? startSizeY;

  ValueGenerator? startSizeZ;

  /// The start turn in radians, counter-clockwise.
  ValueGenerator startRotation;

  /// A mesh's start turns about x and y, after the turn about z.
  ValueGenerator? startRotationX;

  ValueGenerator? startRotationY;

  /// The largest a billboard draws, as a share of the view's height, as Unity's renderer caps it; `null` for none.
  double? maxScreenSize;

  /// The share of particles, from 0 to 1, that start turned the other way and keep turning so.
  double flipRotation;

  ColorGenerator startColor;

  /// The particles' fall, as a multiple of [gravityVector].
  ValueGenerator gravity;

  /// The acceleration of [gravity] 1, in world space. Unity's is its physics gravity.
  final Vector3 gravityVector = Vector3(0, -9.81, 0);

  ValueGenerator emissionOverTime;

  /// Particles per unit the system moves.
  ValueGenerator emissionOverDistance;

  List<Burst> emissionBursts;

  EmitterShape shape;

  List<Behavior> behaviors;

  /// Columns and rows of the material's texture sheet, for [FrameOverLife].
  int tilesX = 1;

  int tilesY = 1;

  /// How far the material's map scrolls per second, as Hovl Studio's shaders scroll their main texture.
  final Vector2 mapSpeed = Vector2();

  /// Draws the particles.
  late final InstancedMesh mesh;

  final List<Particle> particles = [];

  final math.Random _random;

  double _time = 0;
  double _delay = 0;
  double _rate = 0;
  double _distance = 0;
  bool _playing = true;
  bool _started = false;
  final Vector3 _last = Vector3();
  final List<Particle> _pool = [];

  /// Whether it is emitting.
  bool get playing => _playing;

  /// Whether it still has something to show: emitting, or particles alive.
  bool get alive => _playing || particles.isNotEmpty;

  /// Starts over: its particles gone, its cycle from the start.
  void restart() {
    _pool.addAll(particles);
    particles.clear();
    _time = 0;
    _rate = 0;
    _started = false;
    _playing = true;
  }

  /// Stops emitting; the particles alive play out.
  void stop() {
    _playing = false;
  }

  /// Advances the system by [dt] seconds and lays out its particles for [camera].
  void update(double dt, Camera camera) {
    updateMatrixWorld(true);
    if (!_started) {
      _start();
    }

    if (_playing) {
      _emit(dt);
    }

    _simulate(dt);
    _draw(camera);
    if (material case MeshBasicMaterial(:final map?)) {
      map.offset.addScaledVector(mapSpeed, dt);
    }
  }

  void _start() {
    _started = true;
    _delay = startDelay.genValue(0, _random.nextDouble());
    _last.setFromMatrixPosition(matrixWorld);
    if (!prewarm) {
      return;
    }

    for (var t = 0.0; t < duration; t += 1 / 60) {
      _emit(1 / 60);
      _simulate(1 / 60);
    }
  }

  void _emit(double dt) {
    if (_delay > 0) {
      _delay -= dt;
      return;
    }

    final from = _time;
    _time += dt;
    final cycle = (from / duration).floor();
    final t = (from % duration) / duration;
    if (!looping && from >= duration) {
      _playing = false;
      return;
    }

    _rate += emissionOverTime.genValue(t, _random.nextDouble()) * dt;
    final at = _here.setFromMatrixPosition(matrixWorld);
    _distance += at.distanceTo(_last) * emissionOverDistance.genValue(t, _random.nextDouble());
    _last.copy(at);
    for (; _rate >= 1; _rate--) {
      _spawn(t);
    }

    for (; _distance >= 1; _distance--) {
      _spawn(t);
    }

    // The bursts whose moments fall in this frame, [from, from + dt), in each cycle the frame touches: a frame can
    // end one cycle and start the next.
    final last = looping ? ((from + dt) / duration).floor() : 0;
    for (var k = cycle; k <= last; k++) {
      for (final burst in emissionBursts) {
        _burst(burst, k * duration, from, from + dt, t);
      }
    }
  }

  void _burst(Burst burst, double start, double from, double to, double t) {
    final repeats = burst.cycles == 0 ? 1 << 20 : burst.cycles;
    for (var i = 0; i < repeats; i++) {
      final moment = burst.time + i * burst.interval;
      if (moment >= duration) {
        return;
      }

      if (start + moment < from) {
        continue;
      }

      if (start + moment >= to) {
        return;
      }

      if (_random.nextDouble() > burst.probability) {
        continue;
      }

      final count = burst.count.genValue(t, _random.nextDouble()).round();
      for (var n = 0; n < count; n++) {
        _spawn(t);
      }
    }
  }

  void _spawn(double t) {
    if (particles.length >= maxParticles) {
      return;
    }

    final p = _pool.isEmpty ? Particle() : _pool.removeLast();
    for (var i = 0; i < p.randoms.length; i++) {
      p.randoms[i] = _random.nextDouble();
    }

    shape.emit(_random, p.position, _direction);
    final speed = startSpeed.genValue(t, _random.nextDouble());
    p.velocity.copy(_direction).multiplyScalar(speed);
    p.animated.set(0, 0, 0);
    p.age = 0;
    p.life = startLife.genValue(t, _random.nextDouble());
    final size = startSize.genValue(t, _random.nextDouble());
    p.startSize.set(
      size,
      startSizeY?.genValue(t, _random.nextDouble()) ?? size,
      startSizeZ?.genValue(t, _random.nextDouble()) ?? size,
    );
    p.size.copy(p.startSize);
    final flip = _random.nextDouble() < flipRotation;
    p
      ..rotation = startRotation.genValue(t, _random.nextDouble()) * (flip ? -1 : 1)
      ..rotationX = startRotationX?.genValue(t, _random.nextDouble()) ?? 0
      ..rotationY = startRotationY?.genValue(t, _random.nextDouble()) ?? 0;
    startColor.genColor(p.startColor, t, _random.nextDouble());
    p.color.copy(p.startColor);
    p.frame = 0;
    if (worldSpace) {
      p.position.applyMatrix4(matrixWorld);
      p.velocity.transformDirection(matrixWorld).multiplyScalar(speed);
    }

    for (final b in behaviors) {
      b.initialize(p);
    }

    particles.add(p);
  }

  void _simulate(double dt) {
    final t = duration > 0 ? (_time % duration) / duration : 0.0;

    // Gravity acts in world space; a local system's particles take it in the system's space, through its turn and
    // scale.
    _fall.copy(gravityVector).multiplyScalar(gravity.genValue(t, 0) * dt);
    if (!worldSpace) {
      _inverse.copy(matrixWorld).invert();
      _fall.applyMatrix4(_inverse).sub(_origin.set(0, 0, 0).applyMatrix4(_inverse));
    }

    final center = worldSpace ? _here.setFromMatrixPosition(matrixWorld) : _here.set(0, 0, 0);
    for (var i = particles.length - 1; i >= 0; i--) {
      final p = particles[i];
      p.age += dt;
      if (p.age >= p.life) {
        _pool.add(particles.removeAt(i));
        continue;
      }

      p.velocity.add(_fall);
      p.animated.set(0, 0, 0);
      for (final b in behaviors) {
        b.update(p, dt, center);
      }

      p.position.addScaledVector(p.velocity, dt).addScaledVector(p.animated, dt);
    }
  }

  void _draw(Camera camera) {
    final count = particles.length;
    mesh.count = count;
    if (worldSpace) {
      mesh.matrixWorld.identity();
    }

    // The turn a particle starts from, in the particles' space: the camera's, the system's own, or the world's.
    _own.setFromRotationMatrix(matrixWorld).invert();
    switch (alignment) {
      case Alignment.view:
        _view.setFromRotationMatrix(camera.matrixWorld);
        if (!worldSpace) {
          _view.premultiply(_own);
        }
      case Alignment.local:
        _view.identity();
        if (worldSpace) {
          _view.setFromRotationMatrix(matrixWorld);
        }
      case Alignment.world:
        _view.identity();
        if (!worldSpace) {
          _view.copy(_own);
        }
    }

    final matrices = mesh.instanceMatrix.array as Float32List;
    final colors = mesh.instanceColor!.array as Float32List;
    final tiles = tilesX * tilesY;
    if (tiles > 1) {
      mesh.instanceUv ??= InstancedBufferAttribute(Float32List(maxParticles * 4), 4);
    }

    final frames = mesh.instanceUv?.array as Float32List?;
    for (var i = 0; i < count; i++) {
      final p = particles[i];
      switch (renderMode) {
        case RenderMode.billboard:
          _turn.copy(_view).multiply(_spin.setFromAxisAngle(_z, p.rotation));
        case RenderMode.verticalBillboard:
          _upright(camera, p);
        case RenderMode.horizontalBillboard:
          _turn.setFromAxisAngle(_x, -math.pi / 2).multiply(_spin.setFromAxisAngle(_z, p.rotation));
        case RenderMode.mesh:
          _turn.copy(_view).multiply(_spin.setFromEuler(_euler.set(p.rotationX, p.rotationY, p.rotation, 'YXZ')));
      }

      _matrix.compose(p.position, _turn, _capped(p, camera)).toArray(matrices, i * 16);
      colors
        ..[i * 4] = p.color.x
        ..[i * 4 + 1] = p.color.y
        ..[i * 4 + 2] = p.color.z
        ..[i * 4 + 3] = p.color.w;
      if (frames != null) {
        // Frames run left to right and top to bottom, as Unity's texture sheets do; uvs start at the bottom.
        final f = p.frame.floor() % tiles;
        frames
          ..[i * 4] = (f % tilesX) / tilesX
          ..[i * 4 + 1] = 1 - (f ~/ tilesX + 1) / tilesY
          ..[i * 4 + 2] = 1 / tilesX
          ..[i * 4 + 3] = 1 / tilesY;
      }
    }

    mesh.instanceMatrix.needsUpdate = true;
    mesh.instanceColor!.needsUpdate = true;
    mesh.instanceUv?.needsUpdate = true;
  }

  // The particle's size, a billboard's shrunk to [maxScreenSize] of the view's height where it stands.
  Vector3 _capped(Particle p, Camera camera) {
    final cap = maxScreenSize;
    if (cap == null) {
      return p.size;
    }

    if (renderMode == RenderMode.mesh) {
      return p.size;
    }

    if (camera is! PerspectiveCamera) {
      return p.size;
    }

    _toward.copy(p.position);
    if (!worldSpace) {
      _toward.applyMatrix4(matrixWorld);
    }

    // The world height the view spans at the particle's distance, and the particle's world size there.
    final distance = _toward.distanceTo(_here.setFromMatrixPosition(camera.matrixWorld));
    final view = 2 * distance * math.tan(camera.fov * math.pi / 360);
    final world = p.size.x * _scale.setFromMatrixScale(matrixWorld).x;
    if (world <= cap * view) {
      return p.size;
    }

    return _size.copy(p.size).multiplyScalar(cap * view / world);
  }

  // Facing the camera about world y only, then turned by the particle's rotation.
  void _upright(Camera camera, Particle p) {
    _here.setFromMatrixPosition(camera.matrixWorld);
    _toward.copy(p.position);
    if (!worldSpace) {
      _toward.applyMatrix4(matrixWorld);
    }

    _toward.sub(_here);
    _turn.setFromAxisAngle(_y, math.atan2(-_toward.x, -_toward.z));
    if (!worldSpace) {
      _turn.premultiply(_own);
    }

    _turn.multiply(_spin.setFromAxisAngle(_z, p.rotation));
  }

  static final _direction = Vector3();
  static final _here = Vector3();
  static final _toward = Vector3();
  static final _fall = Vector3();
  static final _origin = Vector3();
  static final _scale = Vector3();
  static final _size = Vector3();
  static final _euler = Euler();
  static final _inverse = Matrix4();
  static final _matrix = Matrix4();
  static final _view = Quaternion();
  static final _own = Quaternion();
  static final _turn = Quaternion();
  static final _spin = Quaternion();
  static final _x = Vector3(1, 0, 0);
  static final _y = Vector3(0, 1, 0);
  static final _z = Vector3(0, 0, 1);
}
