import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ent_flutter/ent_flutter.dart';

/// The level's triangles in world space, sorted into columns of [cell] metres so a capsule tests only those near it.
class Collision {
  /// Takes the triangles of every mesh under [root], where they stand.
  Collision(Object3D root, {this.cell = 4}) {
    final corners = <double>[];
    final a = Vector3();
    final b = Vector3();
    final c = Vector3();
    root.updateMatrixWorld(true);
    root.traverse((object) {
      if (object is! Mesh) {
        return;
      }

      final geometry = object.geometry;
      final position = geometry.getAttribute('position')!;
      final index = geometry.getIndex();

      for (var k = 0; k + 2 < (index?.count ?? position.count); k += 3) {
        for (final (corner, vertex) in [(a, k), (b, k + 1), (c, k + 2)]) {
          corner
            ..fromBufferAttribute(position, index?.getX(vertex).toInt() ?? vertex)
            ..applyMatrix4(object.matrixWorld);
          corners.addAll([corner.x, corner.y, corner.z]);
        }
      }
    });
    triangles = Float64List.fromList(corners);

    for (var t = 0; t < count; t++) {
      final box = _box(t);

      for (var x = (box[0] / cell).floor(); x <= (box[3] / cell).floor(); x++) {
        for (var z = (box[2] / cell).floor(); z <= (box[5] / cell).floor(); z++) {
          _columns.putIfAbsent(_key(x, z), () => []).add(t);
        }
      }
    }
  }

  /// The side of a column, in metres.
  final double cell;

  /// Nine numbers a triangle: its corners' x, y and z.
  late final Float64List triangles;

  final Map<int, List<int>> _columns = {};

  int get count => triangles.length ~/ 9;

  static int _key(int x, int z) => (x + 32768) * 65536 + z + 32768;

  // A triangle's bounds: min x, y, z, then max x, y, z.
  List<double> _box(int t) {
    final o = t * 9;
    return [
      math.min(triangles[o], math.min(triangles[o + 3], triangles[o + 6])),
      math.min(triangles[o + 1], math.min(triangles[o + 4], triangles[o + 7])),
      math.min(triangles[o + 2], math.min(triangles[o + 5], triangles[o + 8])),
      math.max(triangles[o], math.max(triangles[o + 3], triangles[o + 6])),
      math.max(triangles[o + 1], math.max(triangles[o + 4], triangles[o + 7])),
      math.max(triangles[o + 2], math.max(triangles[o + 5], triangles[o + 8])),
    ];
  }

  /// The triangles whose columns meet the box from [low] to [high], each once.
  Set<int> near(Vector3 low, Vector3 high) {
    final found = <int>{};

    for (var x = (low.x / cell).floor(); x <= (high.x / cell).floor(); x++) {
      for (var z = (low.z / cell).floor(); z <= (high.z / cell).floor(); z++) {
        found.addAll(_columns[_key(x, z)] ?? const []);
      }
    }

    return found;
  }

  /// The deepest contact of a capsule, the segment from [start] to [end] grown by [radius], with the level: the way
  /// out of it and how far, or `null` where it touches nothing.
  ({Vector3 normal, double depth})? contact(Vector3 start, Vector3 end, double radius) {
    final low = Vector3(math.min(start.x, end.x), math.min(start.y, end.y), math.min(start.z, end.z))
      ..subScalar(radius);
    final high = Vector3(math.max(start.x, end.x), math.max(start.y, end.y), math.max(start.z, end.z))
      ..addScalar(radius);
    final triangle = Triangle();
    final onSegment = Vector3();
    final onTriangle = Vector3();
    ({Vector3 normal, double depth})? deepest;

    for (final t in near(low, high)) {
      final box = _box(t);

      if (box[0] > high.x) {
        continue;
      }

      if (box[3] < low.x) {
        continue;
      }

      if (box[1] > high.y) {
        continue;
      }

      if (box[4] < low.y) {
        continue;
      }

      if (box[2] > high.z) {
        continue;
      }

      if (box[5] < low.z) {
        continue;
      }

      final o = t * 9;
      triangle.a.set(triangles[o], triangles[o + 1], triangles[o + 2]);
      triangle.b.set(triangles[o + 3], triangles[o + 4], triangles[o + 5]);
      triangle.c.set(triangles[o + 6], triangles[o + 7], triangles[o + 8]);
      final found = _push(start, end, radius, triangle, onSegment, onTriangle);

      if (found == null) {
        continue;
      }

      if (deepest == null || found.depth > deepest.depth) {
        deepest = found;
      }
    }

    return deepest;
  }

  // The way out of [triangle] for the capsule, if it overlaps it.
  static ({Vector3 normal, double depth})? _push(
    Vector3 start,
    Vector3 end,
    double radius,
    Triangle triangle,
    Vector3 onSegment,
    Vector3 onTriangle,
  ) {
    final plane = triangle.getNormal(Vector3());

    // Degenerate triangles have no side to push out of.
    if (plane.lengthSq() == 0) {
      return null;
    }

    final ds = Vector3().subVectors(start, triangle.a).dot(plane);
    final de = Vector3().subVectors(end, triangle.a).dot(plane);

    // The segment passes through the triangle: out along its normal, to the side of the segment's middle, past the end
    // that went through.
    if (ds * de < 0) {
      if (triangle.containsPoint(Vector3().copy(start).lerp(end, ds / (ds - de)))) {
        final normal = plane.clone();

        if (ds + de < 0) {
          normal.negate();
        }

        return (normal: normal, depth: radius + math.min(ds.abs(), de.abs()));
      }
    }

    final distance = math.sqrt(_closest(start, end, triangle, onSegment, onTriangle));

    if (distance >= radius) {
      return null;
    }

    // Touching the triangle's plane exactly: out along its normal.
    if (distance == 0) {
      return (normal: plane, depth: radius);
    }

    return (normal: Vector3().subVectors(onSegment, onTriangle).divideScalar(distance), depth: radius - distance);
  }

  // The squared distance between the segment from [p] to [q] and [triangle], with the closest points on each.
  static double _closest(Vector3 p, Vector3 q, Triangle triangle, Vector3 onSegment, Vector3 onTriangle) {
    var best = double.infinity;
    final s = Vector3();
    final t = Vector3();

    for (final end in [p, q]) {
      triangle.closestPointToPoint(end, t);
      final d = end.distanceToSquared(t);

      if (d < best) {
        best = d;
        onSegment.copy(end);
        onTriangle.copy(t);
      }
    }

    for (final (a, b) in [(triangle.a, triangle.b), (triangle.b, triangle.c), (triangle.c, triangle.a)]) {
      _segments(p, q, a, b, s, t);
      final d = s.distanceToSquared(t);

      if (d < best) {
        best = d;
        onSegment.copy(s);
        onTriangle.copy(t);
      }
    }

    return best;
  }

  // The closest points [s] on the segment from [p1] to [q1] and [t] on the one from [p2] to [q2] (Ericson, Real-Time
  // Collision Detection, 5.1.9).
  static void _segments(Vector3 p1, Vector3 q1, Vector3 p2, Vector3 q2, Vector3 s, Vector3 t) {
    final d1 = Vector3().subVectors(q1, p1);
    final d2 = Vector3().subVectors(q2, p2);
    final r = Vector3().subVectors(p1, p2);
    final a = d1.dot(d1);
    final e = d2.dot(d2);
    final f = d2.dot(r);
    var u = 0.0;
    var v = 0.0;

    if (a <= 1e-12) {
      if (e <= 1e-12) {
        s.copy(p1);
        t.copy(p2);
        return;
      }

      v = (f / e).clamp(0.0, 1.0);
    } else {
      final c = d1.dot(r);

      if (e <= 1e-12) {
        u = (-c / a).clamp(0.0, 1.0);
      } else {
        final b = d1.dot(d2);
        final denominator = a * e - b * b;

        if (denominator != 0) {
          u = ((b * f - c * e) / denominator).clamp(0.0, 1.0);
        }

        v = (b * u + f) / e;

        if (v < 0) {
          v = 0;
          u = (-c / a).clamp(0.0, 1.0);
        } else if (v > 1) {
          v = 1;
          u = ((b - c) / a).clamp(0.0, 1.0);
        }
      }
    }

    s.copy(p1).addScaledVector(d1, u);
    t.copy(p2).addScaledVector(d2, v);
  }
}
