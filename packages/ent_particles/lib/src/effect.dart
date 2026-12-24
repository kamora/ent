part of '../ent_particles.dart';

/// A group of particle systems played together, as a Unity prefab of particle systems: read from ent_particles' JSON,
/// as a converter writes it from Unity's.
///
/// Each system's place, timing, start values, emission, shape, behaviours, render mode and material come from the
/// JSON; textures come through the loader's callback, so several effects can share them.
class ParticleEffect extends Group {
  ParticleEffect(this.systems) {
    type = 'ParticleEffect';
    for (final s in systems) {
      add(s);
    }
  }

  final List<ParticleSystem> systems;

  /// Whether any system still has something to show.
  bool get alive => systems.any((s) => s.alive);

  /// Advances every system by [dt] seconds and lays out its particles for [camera].
  void update(double dt, Camera camera) {
    for (final s in systems) {
      s.update(dt, camera);
    }
  }

  void restart() {
    for (final s in systems) {
      s.restart();
    }
  }

  /// Stops emitting; the particles alive play out.
  void stop() {
    for (final s in systems) {
      s.stop();
    }
  }

  /// The effect [json] describes, its textures from [texture] and its meshes from [mesh] by their paths in the
  /// JSON (the built-in "sphere", "quad" and "cube" need none), loaded first. [gravity] is the acceleration of a
  /// system's gravity 1; Unity's is its physics gravity, -9.81 along y unless a game sets it.
  static Future<ParticleEffect> load(
    Map<String, Object?> json,
    Future<Texture> Function(String path) texture, {
    Future<BufferGeometry> Function(String path)? mesh,
    Vector3? gravity,
    int? seed,
  }) async {
    final textures = {for (final path in texturesOf(json)) path: await texture(path)};
    final geometries = <String, BufferGeometry>{};
    for (final path in meshesOf(json)) {
      if (mesh == null) {
        throw ArgumentError.value(path, 'mesh', 'needs a mesh loader');
      }

      geometries[path] = await mesh(path);
    }

    return ParticleEffect.fromJson(json, textures: textures, meshes: geometries, gravity: gravity, seed: seed);
  }

  /// The effect [json] describes, with its [textures] and [meshes] by their paths in the JSON, already loaded.
  factory ParticleEffect.fromJson(
    Map<String, Object?> json, {
    required Map<String, Texture> textures,
    Map<String, BufferGeometry> meshes = const {},
    Vector3? gravity,
    int? seed,
  }) {
    final systems = <ParticleSystem>[];
    var n = 0;
    for (final s in _systems(json)) {
      final system = _system(s, textures, meshes, seed == null ? null : seed + n++);
      if (gravity != null) {
        system.gravityVector.copy(gravity);
      }

      systems.add(system);
    }

    return ParticleEffect(systems)..name = json['name'] as String? ?? '';
  }

  /// The textures [json] uses, by their paths.
  static Set<String> texturesOf(Map<String, Object?> json) => {
    for (final s in _systems(json)) ?(s['material']! as Map<String, Object?>)['map'] as String?,
  };

  /// The meshes [json] uses, by their paths, besides the built-in ones.
  static Set<String> meshesOf(Map<String, Object?> json) => {
    for (final s in _systems(json))
      if (s['mesh'] case final String path when !_builtins.contains(path)) path,
  };

  static const _builtins = {'sphere', 'quad', 'cube'};

  static Iterable<Map<String, Object?>> _systems(Map<String, Object?> json) {
    return (json['systems']! as List).cast<Map<String, Object?>>();
  }

  static ParticleSystem _system(
    Map<String, Object?> j,
    Map<String, Texture> textures,
    Map<String, BufferGeometry> meshes,
    int? seed,
  ) {
    final mode = RenderMode.values.firstWhere((m) => m.name == j['renderMode'], orElse: () => RenderMode.billboard);
    final size = j['startSize'];
    final shape = j['shape'] as Map<String, Object?>?;
    final bursts = (j['bursts'] as List? ?? const []).cast<Map<String, Object?>>();
    final system =
        ParticleSystem(
            material: _material(j['material']! as Map<String, Object?>, textures),
            geometry: _geometry(j['mesh'] as String?, meshes),
            renderMode: mode,
            alignment: Alignment.values.firstWhere((a) => a.name == j['alignment'], orElse: () => Alignment.view),
            maxParticles: (j['maxParticles'] as num? ?? 1000).toInt(),
            duration: _double(j['duration'], 5),
            looping: j['looping'] as bool? ?? true,
            prewarm: j['prewarm'] as bool? ?? false,
            worldSpace: j['worldSpace'] as bool? ?? false,
            startDelay: _value(j['startDelay']),
            startLife: _value(j['startLife'] ?? 5),
            startSpeed: _value(j['startSpeed'] ?? 5),
            startSize: _value(size is List ? size[0] : size ?? 1),
            startSizeY: size is List ? _value(size[1]) : null,
            startSizeZ: size is List ? _value(size[2]) : null,
            startRotation: _value(j['startRotation']),
            startRotationX: j.containsKey('startRotationX') ? _value(j['startRotationX']) : null,
            startRotationY: j.containsKey('startRotationY') ? _value(j['startRotationY']) : null,
            maxScreenSize: (j['maxSize'] as num?)?.toDouble(),
            flipRotation: _double(j['flipRotation'], 0),
            startColor: _color(j['startColor'] ?? const [1, 1, 1, 1]),
            gravity: _value(j['gravity']),
            emissionOverTime: _value(j['emissionOverTime'] ?? 10),
            emissionOverDistance: _value(j['emissionOverDistance']),
            emissionBursts: [
              for (final b in bursts)
                Burst(
                  time: _double(b['time'], 0),
                  count: _value(b['count'] ?? 1),
                  cycles: (b['cycles'] as num? ?? 1).toInt(),
                  interval: _double(b['interval'], 0.01),
                  probability: _double(b['probability'], 1),
                ),
            ],
            shape: shape == null ? PointEmitter() : _shape(shape),
            behaviors: [for (final b in (j['behaviors'] as List? ?? const [])) ?_behavior(b as Map<String, Object?>)],
            seed: seed,
          )
          ..name = j['name'] as String? ?? ''
          ..renderOrder = ((j['renderOrder'] as num? ?? 0) * 1000 - (j['sortingFudge'] as num? ?? 0)).round();
    system.mesh.renderOrder = system.renderOrder;
    _place(system, j);
    final tiles = j['tiles'] as List?;
    if (tiles != null) {
      system
        ..tilesX = (tiles[0] as num).toInt()
        ..tilesY = (tiles[1] as num).toInt();
    }

    final speed = (j['material']! as Map<String, Object?>)['mapSpeed'] as List?;
    if (speed != null) {
      system.mapSpeed.set((speed[0] as num).toDouble(), (speed[1] as num).toDouble());
    }

    return system;
  }

  static void _place(Object3D o, Map<String, Object?> j) {
    final p = j['position'] as List?;
    if (p != null) {
      o.position.set(_n(p[0]), _n(p[1]), _n(p[2]));
    }

    final q = j['quaternion'] as List?;
    if (q != null) {
      o.quaternion.set(_n(q[0]), _n(q[1]), _n(q[2]), _n(q[3]));
    }

    final s = j['scale'] as List?;
    if (s != null) {
      o.scale.set(_n(s[0]), _n(s[1]), _n(s[2]));
    }
  }

  static BufferGeometry? _geometry(String? name, Map<String, BufferGeometry> meshes) {
    switch (name) {
      case null:
        return null;

      // Unity's built-in sphere, quad and cube, a unit across.
      case 'sphere':
        return SphereGeometry(0.5, 24, 16);
      case 'quad':
        return PlaneGeometry(1, 1);
      case 'cube':
        return BoxGeometry(1, 1, 1);
    }

    final mesh = meshes[name];
    if (mesh == null) {
      throw ArgumentError.value(name, 'meshes', 'has no such mesh');
    }

    return mesh;
  }

  static Material _material(Map<String, Object?> j, Map<String, Texture> textures) {
    final path = j['map'] as String?;

    // A map that scrolls takes a clone of its texture, sharing the image, so each effect scrolls its own.
    final shared = path == null ? null : textures[path];
    final map = j.containsKey('mapSpeed') ? shared?.clone() : shared;
    if (map != null) {
      map
        ..wrapS = RepeatWrapping
        ..wrapT = RepeatWrapping;
      final repeat = j['mapRepeat'] as List?;
      if (repeat != null) {
        map.repeat.set(_n(repeat[0]), _n(repeat[1]));
      }

      final offset = j['mapOffset'] as List?;
      if (offset != null) {
        map.offset.set(_n(offset[0]), _n(offset[1]));
      }
    }

    final c = (j['color'] as List? ?? const [1, 1, 1, 1]).map(_n).toList();
    final gradient = j['vGradient'] as Map<String, Object?>?;
    final (light, alpha, intensity) = gradient == null ? (null, null, 1.0) : _loot(gradient);
    return MeshBasicMaterial({
      'map': ?map,
      'lightMap': ?light,
      'lightMapIntensity': intensity,
      'alphaMap': ?alpha,
      'color': Color(c[0], c[1], c[2]),
      'opacity': c[3],
      'transparent': true,
      'depthWrite': false,
      'side': DoubleSide,
      'blending': j['blending'] == 'additive' ? AdditiveBlending : NormalBlending,
    });
  }

  /// A material's vGradient, SandalStudio's Loot shader as a basic material reads it: a color blended [from] [to]
  /// by contrast times v, times a mask of v, `saturate(((1 - v) power) ^ internal * (v power) ^ external * scale)`,
  /// as a light map (its peak in the intensity, which a basic material divides by pi) and an alpha map.
  static (DataTexture, DataTexture, double) _loot(Map<String, Object?> j) {
    const rows = 64;
    final from = (j['from']! as List).map(_n).toList();
    final to = (j['to']! as List).map(_n).toList();
    final contrast = _double(j['contrast'], 1);
    final power = _double(j['power'], 1);
    final internal = _double(j['internal'], 1);
    final external = _double(j['external'], 1);
    final scale = _double(j['scale'], 1);
    final colors = Float64List(rows * 4);
    for (var i = 0; i < rows; i++) {
      final v = i / (rows - 1);
      final k = contrast * v;
      final mask = (_pow((1 - v) * power, internal) * _pow(v * power, external) * scale).clamp(0.0, 1.0);
      for (var c = 0; c < 4; c++) {
        colors[i * 4 + c] = (from[c] + (to[c] - from[c]) * k) * mask;
      }
    }

    var peak = 0.0;
    for (var i = 0; i < rows; i++) {
      for (var c = 0; c < 3; c++) {
        peak = math.max(peak, colors[i * 4 + c]);
      }
    }

    final light = Uint8List(rows * 4);
    final alpha = Uint8List(rows * 4);
    for (var i = 0; i < rows; i++) {
      for (var c = 0; c < 3; c++) {
        light[i * 4 + c] = peak > 0 ? (colors[i * 4 + c].clamp(0.0, peak) / peak * 255).round() : 0;
      }

      final a = (colors[i * 4 + 3].clamp(0.0, 1.0) * 255).round();
      light[i * 4 + 3] = 255;
      alpha
        ..[i * 4] = a
        ..[i * 4 + 1] = a
        ..[i * 4 + 2] = a
        ..[i * 4 + 3] = 255;
    }

    DataTexture texture(Uint8List data) => DataTexture(data, 1, rows)
      ..magFilter = LinearFilter
      ..minFilter = LinearFilter
      ..needsUpdate = true;
    return (texture(light), texture(alpha), peak * math.pi);
  }

  // Unity's pow, as the shader computes it: 0 to a power of 0 or less is 1 or infinity, which saturate then caps.
  static double _pow(double base, double exponent) {
    if (base <= 0) {
      return exponent <= 0 ? double.infinity : 0;
    }

    return math.pow(base, exponent).toDouble();
  }

  static EmitterShape _shape(Map<String, Object?> j) {
    final radius = _double(j['radius'], 1);
    final thickness = _double(j['thickness'], 1);
    final arc = _double(j['arc'], 360);
    final EmitterShape shape = switch (j['type']) {
      'sphere' => SphereEmitter(radius: radius, thickness: thickness, arc: arc),
      'hemisphere' => HemisphereEmitter(radius: radius, thickness: thickness, arc: arc),
      'circle' => CircleEmitter(radius: radius, thickness: thickness, arc: arc),
      'cone' || 'coneVolume' => ConeEmitter(
        radius: radius,
        thickness: thickness,
        arc: arc,
        angle: _double(j['angle'], 25),
        length: _double(j['length'], 5),
        volume: j['type'] == 'coneVolume',
      ),
      'box' => BoxEmitter(emitFrom: j['emitFrom'] as String? ?? 'volume'),
      'edge' => EdgeEmitter(radius: radius),
      'rectangle' => RectangleEmitter(),
      'donut' => DonutEmitter(
        radius: radius,
        donutRadius: _double(j['donutRadius'], 0.2),
        thickness: thickness,
        arc: arc,
      ),
      _ => PointEmitter(),
    };
    final p = j['position'] as List?;
    if (p != null) {
      shape.position.set(_n(p[0]), _n(p[1]), _n(p[2]));
    }

    final q = j['quaternion'] as List?;
    if (q != null) {
      shape.quaternion.set(_n(q[0]), _n(q[1]), _n(q[2]), _n(q[3]));
    }

    final s = j['scale'] as List?;
    if (s != null) {
      shape.scale.set(_n(s[0]), _n(s[1]), _n(s[2]));
    }

    shape
      ..randomDirection = _double(j['randomDirection'], 0)
      ..sphericalDirection = _double(j['sphericalDirection'], 0);
    return shape;
  }

  static Behavior? _behavior(Map<String, Object?> j) {
    switch (j['type']) {
      case 'ColorOverLife':
        return ColorOverLife(_color(j['color']));
      case 'SizeOverLife':
        return SizeOverLife(
          _value(j['size']),
          y: j.containsKey('y') ? _value(j['y']) : null,
          z: j.containsKey('z') ? _value(j['z']) : null,
        );
      case 'RotationOverLife':
        return RotationOverLife(
          _value(j['angularVelocity']),
          x: j.containsKey('x') ? _value(j['x']) : null,
          y: j.containsKey('y') ? _value(j['y']) : null,
        );
      case 'VelocityOverLife':
        final orbital = j['orbital'] as List?;
        final offset = j['orbitalOffset'] as List?;
        return VelocityOverLife(
          _value(j['x']),
          _value(j['y']),
          _value(j['z']),
          orbital: orbital?.map(_value).toList(),
          orbitalOffset: offset?.map(_value).toList(),
          radial: j.containsKey('radial') ? _value(j['radial']) : null,
          speedModifier: j.containsKey('speedModifier') ? _value(j['speedModifier']) : null,
        );
      case 'LimitSpeedOverLife':
        return LimitSpeedOverLife(
          _value(j['speed']),
          dampen: _double(j['dampen'], 0),
          drag: j.containsKey('drag') ? _value(j['drag']) : null,
        );
      case 'Noise':
        return Noise(
          strength: _value(j['strength']),
          frequency: _double(j['frequency'], 0.5),
          scrollSpeed: _value(j['scrollSpeed']),
          damping: j['damping'] as bool? ?? true,
          octaves: (j['octaves'] as num? ?? 1).toInt(),
          octaveMultiplier: _double(j['octaveMultiplier'], 0.5),
          octaveScale: _double(j['octaveScale'], 2),
          positionAmount: _value(j['positionAmount'] ?? 1),
        );
      case 'FrameOverLife':
        return FrameOverLife(_value(j['frame']), startFrame: _value(j['startFrame']), cycles: _double(j['cycles'], 1));
      case 'RotationBySpeed':
        final range = j['range']! as List;
        return RotationBySpeed(_value(j['angularVelocity']), (_n(range[0]), _n(range[1])));
      default:
        return null;
    }
  }

  /// A VALUE of the JSON: a number, {"between"}, {"curve"} or {"curves"}.
  static ValueGenerator _value(Object? j) {
    if (j == null) {
      return const ConstantValue(0);
    }

    if (j is num) {
      return ConstantValue(j.toDouble());
    }

    final m = j as Map<String, Object?>;
    final scale = _double(m['scale'], 1);
    if (m['between'] case [final a, final b]) {
      return IntervalValue(_n(a), _n(b));
    }

    if (m['curves'] case [final a, final b]) {
      return CurveInterval(_curve(a), _curve(b), scale: scale);
    }

    return PiecewiseBezier(_curve(m['curve']).segments, scale: scale);
  }

  static PiecewiseBezier _curve(Object? j) {
    return PiecewiseBezier([
      for (final s in (j! as List).cast<List<Object?>>()) (Bezier(_n(s[1]), _n(s[2]), _n(s[3]), _n(s[4])), _n(s[0])),
    ]);
  }

  /// A COLOR of the JSON: [r, g, b, a], {"between"}, {"gradient"}, {"gradients"} or {"random"}.
  static ColorGenerator _color(Object? j) {
    if (j is List) {
      return ConstantColor(_vector4(j));
    }

    final m = j! as Map<String, Object?>;
    if (m['between'] case [final List<Object?> a, final List<Object?> b]) {
      return ColorRange(_vector4(a), _vector4(b));
    }

    if (m['gradients'] case [final a, final b]) {
      return RandomColorBetweenGradient(_gradient(a), _gradient(b));
    }

    if (m.containsKey('random')) {
      return RandomColor(_gradient(m['random']));
    }

    return _gradient(m['gradient']);
  }

  static Gradient _gradient(Object? j) {
    final m = j! as Map<String, Object?>;
    return Gradient(
      [for (final k in (m['color']! as List).cast<List<Object?>>()) (_n(k[0]), Vector3(_n(k[1]), _n(k[2]), _n(k[3])))],
      [for (final k in (m['alpha']! as List).cast<List<Object?>>()) (_n(k[0]), _n(k[1]))],
      fixed: m['fixed'] as bool? ?? false,
    );
  }

  static Vector4 _vector4(List<Object?> j) => Vector4(_n(j[0]), _n(j[1]), _n(j[2]), _n(j[3]));

  static double _n(Object? v) => (v! as num).toDouble();

  static double _double(Object? v, double fallback) => (v as num?)?.toDouble() ?? fallback;
}
