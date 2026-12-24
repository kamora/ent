part of '../ent_particles.dart';

/// Something a particle system does to each particle over its life, every frame, in the order of the system's
/// behaviours. [center] is the system's origin in the particles' space.
abstract class Behavior {
  const Behavior();

  /// Runs once, as a particle starts.
  void initialize(Particle particle) {}

  void update(Particle particle, double dt, Vector3 center);
}

/// The particle's start color times [color] over its life: Unity's color over lifetime.
class ColorOverLife extends Behavior {
  ColorOverLife(this.color);

  final ColorGenerator color;

  @override
  void update(Particle particle, double dt, Vector3 center) {
    color.genColor(particle.color, particle.t, particle.randoms[0]).multiply(particle.startColor);
  }
}

/// The particle's start size times [size] over its life, or along x, y and z by [size], [y] and [z].
class SizeOverLife extends Behavior {
  SizeOverLife(this.size, {this.y, this.z});

  final ValueGenerator size;

  final ValueGenerator? y;

  final ValueGenerator? z;

  @override
  void update(Particle particle, double dt, Vector3 center) {
    final t = particle.t;
    final r = particle.randoms[1];
    final x = size.genValue(t, r);
    particle.size
      ..copy(particle.startSize)
      ..x *= x
      ..y *= y?.genValue(t, r) ?? x
      ..z *= z?.genValue(t, r) ?? x;
  }
}

/// Turns the particle at [angularVelocity] radians per second, counter-clockwise, and a mesh about x and y at [x]
/// and [y]: Unity's rotation over lifetime.
class RotationOverLife extends Behavior {
  RotationOverLife(this.angularVelocity, {this.x, this.y});

  final ValueGenerator angularVelocity;

  final ValueGenerator? x;

  final ValueGenerator? y;

  @override
  void update(Particle particle, double dt, Vector3 center) {
    final t = particle.t;
    final r = particle.randoms[2];
    particle
      ..rotation += angularVelocity.genValue(t, r) * dt
      ..rotationX += (x?.genValue(t, r) ?? 0) * dt
      ..rotationY += (y?.genValue(t, r) ?? 0) * dt;
  }
}

/// Unity's velocity over lifetime: a velocity along x, y and z that moves the particle each frame without adding
/// to its own; an [orbital] angular velocity (radians per second about x, y and z) that turns it about the system's
/// centre, moved by [orbitalOffset]; a [radial] speed out from that centre; and a [speedModifier] on its own velocity.
class VelocityOverLife extends Behavior {
  VelocityOverLife(this.x, this.y, this.z, {this.orbital, this.orbitalOffset, this.radial, this.speedModifier});

  final ValueGenerator x;

  final ValueGenerator y;

  final ValueGenerator z;

  final List<ValueGenerator>? orbital;

  final List<ValueGenerator>? orbitalOffset;

  final ValueGenerator? radial;

  final ValueGenerator? speedModifier;

  @override
  void update(Particle particle, double dt, Vector3 center) {
    final t = particle.t;
    final r = particle.randoms[3];
    particle.animated.add(_v.set(x.genValue(t, r), y.genValue(t, r), z.genValue(t, r)));
    final pivot = _pivot.copy(center);
    final offset = orbitalOffset;
    if (offset != null) {
      pivot.add(_v.set(offset[0].genValue(t, r), offset[1].genValue(t, r), offset[2].genValue(t, r)));
    }

    final spin = orbital;
    if (spin != null) {
      _w.set(spin[0].genValue(t, r), spin[1].genValue(t, r), spin[2].genValue(t, r));
      final angle = _w.length() * dt;
      if (angle > 0) {
        _q.setFromAxisAngle(_w.normalize(), angle);
        particle.position.sub(pivot).applyQuaternion(_q).add(pivot);
      }
    }

    final out = radial;
    if (out != null) {
      _v.copy(particle.position).sub(pivot);
      if (_v.lengthSq() > 0) {
        particle.animated.addScaledVector(_v.normalize(), out.genValue(t, r));
      }
    }

    final modifier = speedModifier;
    if (modifier != null) {
      particle.animated.addScaledVector(particle.velocity, modifier.genValue(t, r) - 1);
    }
  }

  static final _v = Vector3();
  static final _w = Vector3();
  static final _pivot = Vector3();
  static final _q = Quaternion();
}

/// Slows the particle's own velocity toward [speed] by [dampen] of the excess each frame, as Unity's limit velocity
/// over lifetime does at its 60 frames a second, and by [drag] per second.
class LimitSpeedOverLife extends Behavior {
  LimitSpeedOverLife(this.speed, {this.dampen = 0, this.drag});

  final ValueGenerator speed;

  final double dampen;

  final ValueGenerator? drag;

  @override
  void update(Particle particle, double dt, Vector3 center) {
    final limit = speed.genValue(particle.t, particle.randoms[3]);
    final current = particle.velocity.length();
    if (current > limit) {
      // Unity applies the dampen once a frame; scaled to the frame's share of 1/60 s, it is the same at 60 Hz.
      final share = 1 - math.pow(1 - dampen, dt * 60).toDouble();
      particle.velocity.multiplyScalar((current - (current - limit) * share) / current);
    }

    final d = drag;
    if (d != null) {
      particle.velocity.multiplyScalar(math.max(0, 1 - d.genValue(particle.t, particle.randoms[3]) * dt));
    }
  }
}

/// Moves the particle by smooth noise of [strength] at [frequency], scrolling at [scrollSpeed], in [octaves] layers:
/// Unity's noise module on position. With [damping], the strength is divided by the frequency, as Unity does.
class Noise extends Behavior {
  Noise({
    required this.strength,
    this.frequency = 0.5,
    ValueGenerator? scrollSpeed,
    this.damping = true,
    this.octaves = 1,
    this.octaveMultiplier = 0.5,
    this.octaveScale = 2,
    ValueGenerator? positionAmount,
  }) : scrollSpeed = scrollSpeed ?? const ConstantValue(0),
       positionAmount = positionAmount ?? const ConstantValue(1);

  final ValueGenerator strength;

  final double frequency;

  final ValueGenerator scrollSpeed;

  final bool damping;

  final int octaves;

  final double octaveMultiplier;

  final double octaveScale;

  final ValueGenerator positionAmount;

  @override
  void update(Particle particle, double dt, Vector3 center) {
    final t = particle.t;
    final amount = positionAmount.genValue(t, particle.randoms[2]);
    if (amount == 0) {
      return;
    }

    // The field drifts with the particle's age, so each particle wanders on its own.
    final scroll = scrollSpeed.genValue(t, 0) * particle.age;
    var power = strength.genValue(t, particle.randoms[2]) * amount;
    if (damping) {
      power /= frequency;
    }

    var f = frequency;
    final p = particle.position;
    for (var i = 0; i < octaves; i++) {
      particle.animated.add(
        _v.set(
          _wave(p.y * f, p.z * f, scroll + 11.3 * i),
          _wave(p.z * f, p.x * f, scroll + 23.9 * i),
          _wave(p.x * f, p.y * f, scroll + 37.1 * i),
        )..multiplyScalar(power),
      );
      f *= octaveScale;
      power *= octaveMultiplier;
    }
  }

  // A smooth value from -1 to 1 that varies with a and b and drifts with s: sums of sines at unrelated frequencies,
  // standing in for Unity's curl noise, which the effects use only as a gentle wander.
  static double _wave(double a, double b, double s) {
    return (math.sin(a * 1.7 + s * 2.3) * math.cos(b * 1.3 - s * 1.1) + math.sin(a * 0.9 - b * 1.9 + s * 1.7)) / 2;
  }

  static final _v = Vector3();
}

/// Steps through a texture sheet: [frame] (in frames) over the particle's life, from [startFrame], [cycles] times.
class FrameOverLife extends Behavior {
  FrameOverLife(this.frame, {ValueGenerator? startFrame, this.cycles = 1})
    : startFrame = startFrame ?? const ConstantValue(0);

  final ValueGenerator frame;

  final ValueGenerator startFrame;

  final double cycles;

  @override
  void update(Particle particle, double dt, Vector3 center) {
    final t = (particle.t * cycles) % 1;
    particle.frame = startFrame.genValue(0, particle.randoms[0]) + frame.genValue(t, particle.randoms[0]);
  }
}

/// Turns the particle at [angularVelocity] radians per second by its speed across [range]: Unity's rotation by speed.
class RotationBySpeed extends Behavior {
  RotationBySpeed(this.angularVelocity, this.range);

  final ValueGenerator angularVelocity;

  /// The speeds that map to 0 and 1.
  final (double, double) range;

  @override
  void update(Particle particle, double dt, Vector3 center) {
    final (low, high) = range;
    final speed = _v.copy(particle.velocity).add(particle.animated).length();
    final t = high > low ? ((speed - low) / (high - low)).clamp(0.0, 1.0) : 0.0;
    particle.rotation += angularVelocity.genValue(t, particle.randoms[2]) * dt;
  }

  static final _v = Vector3();
}
