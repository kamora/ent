part of '../ent_particles.dart';

/// A number a particle system draws: at a moment [t] from 0 to 1 (of the system's duration for a start value, of a
/// particle's life for a behaviour), and a [random] from 0 to 1 that picks within a range.
abstract class ValueGenerator {
  const ValueGenerator();

  double genValue(double t, double random);
}

/// Always [value].
class ConstantValue extends ValueGenerator {
  const ConstantValue(this.value);

  final double value;

  @override
  double genValue(double t, double random) => value;
}

/// Between [a] and [b], by the random.
class IntervalValue extends ValueGenerator {
  const IntervalValue(this.a, this.b);

  final double a;

  final double b;

  @override
  double genValue(double t, double random) => a + (b - a) * random;
}

/// A cubic Bézier segment from [p0] to [p3] over its part of a curve, [p1] and [p2] its inner control values.
class Bezier {
  const Bezier(this.p0, this.p1, this.p2, this.p3);

  final double p0;

  final double p1;

  final double p2;

  final double p3;

  /// The value at [u], from 0 to 1 along the segment.
  double at(double u) {
    final v = 1 - u;
    return v * v * v * p0 + 3 * v * v * u * p1 + 3 * v * u * u * p2 + u * u * u * p3;
  }
}

/// A curve of Bézier segments, each from its start time to the next one's (the last to 1), times [scale]: before the
/// first segment it holds the first value, after the last the last value.
class PiecewiseBezier extends ValueGenerator {
  const PiecewiseBezier(this.segments, {this.scale = 1});

  /// The segments with their start times, in order.
  final List<(Bezier, double)> segments;

  final double scale;

  @override
  double genValue(double t, double random) => scale * at(t);

  /// The curve's own value at [t], unscaled.
  double at(double t) {
    final (first, start) = segments.first;
    if (t <= start) {
      return first.p0;
    }

    for (var i = 0; i < segments.length; i++) {
      final (segment, from) = segments[i];
      final to = i + 1 < segments.length ? segments[i + 1].$2 : 1.0;
      if (t > to) {
        continue;
      }

      return segment.at(to > from ? (t - from) / (to - from) : 0);
    }

    return segments.last.$1.p3;
  }
}

/// Between two curves at each moment, by the random, times [scale]: Unity's "random between two curves".
class CurveInterval extends ValueGenerator {
  const CurveInterval(this.a, this.b, {this.scale = 1});

  final PiecewiseBezier a;

  final PiecewiseBezier b;

  final double scale;

  @override
  double genValue(double t, double random) {
    final low = a.at(t);
    return scale * (low + (b.at(t) - low) * random);
  }
}

/// A color a particle system draws, as RGBA, at a moment [t] from 0 to 1 and with a [random] from 0 to 1.
abstract class ColorGenerator {
  const ColorGenerator();

  /// Writes the color into [out] and returns it.
  Vector4 genColor(Vector4 out, double t, double random);
}

/// Always [color].
class ConstantColor extends ColorGenerator {
  ConstantColor(this.color);

  final Vector4 color;

  @override
  Vector4 genColor(Vector4 out, double t, double random) => out.copy(color);
}

/// Between [a] and [b], by the random.
class ColorRange extends ColorGenerator {
  ColorRange(this.a, this.b);

  final Vector4 a;

  final Vector4 b;

  @override
  Vector4 genColor(Vector4 out, double t, double random) => out.copy(a).lerp(b, random);
}

/// Color keys and alpha keys over 0 to 1, each blended between its neighbours, as a Unity Gradient; a [fixed] one
/// steps to each key's value instead.
class Gradient extends ColorGenerator {
  Gradient(this.colors, this.alphas, {this.fixed = false});

  /// The color keys, (time, rgb), in order.
  final List<(double, Vector3)> colors;

  /// The alpha keys, (time, alpha), in order.
  final List<(double, double)> alphas;

  final bool fixed;

  @override
  Vector4 genColor(Vector4 out, double t, double random) {
    final rgb = _color(t);
    return out.set(rgb.x, rgb.y, rgb.z, _alpha(t));
  }

  Vector3 _color(double t) {
    final (first, color) = colors.first;
    if (t <= first) {
      return _rgb.copy(color);
    }

    for (var i = 1; i < colors.length; i++) {
      final (to, b) = colors[i];
      if (t > to) {
        continue;
      }

      if (fixed) {
        return _rgb.copy(b);
      }

      final (from, a) = colors[i - 1];
      return _rgb.copy(a).lerp(b, (t - from) / (to - from));
    }

    return _rgb.copy(colors.last.$2);
  }

  double _alpha(double t) {
    final (first, alpha) = alphas.first;
    if (t <= first) {
      return alpha;
    }

    for (var i = 1; i < alphas.length; i++) {
      final (to, b) = alphas[i];
      if (t > to) {
        continue;
      }

      if (fixed) {
        return b;
      }

      final (from, a) = alphas[i - 1];
      return a + (b - a) * (t - from) / (to - from);
    }

    return alphas.last.$2;
  }

  static final _rgb = Vector3();
}

/// Between two gradients at each moment, by the random.
class RandomColorBetweenGradient extends ColorGenerator {
  RandomColorBetweenGradient(this.a, this.b);

  final Gradient a;

  final Gradient b;

  @override
  Vector4 genColor(Vector4 out, double t, double random) {
    a.genColor(out, t, random);
    return out.lerp(b.genColor(_other, t, random), random);
  }

  static final _other = Vector4();
}

/// A color of [gradient] at a random moment, whatever the moment: Unity's "random color".
class RandomColor extends ColorGenerator {
  RandomColor(this.gradient);

  final Gradient gradient;

  @override
  Vector4 genColor(Vector4 out, double t, double random) => gradient.genColor(out, random, random);
}
