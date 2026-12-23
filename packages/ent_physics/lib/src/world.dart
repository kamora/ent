part of '../ent_physics.dart';

/// The bodies and colliders that move and touch together, advanced by [step].
class PhysicsWorld {
  /// The bodies; each touches the colliders, not the other bodies.
  final List<SphereBody> bodies = [];

  final List<Collider> colliders = [];

  /// In units per second squared.
  final Vector3 gravity = Vector3(0, -9.81, 0);

  /// The closing speed a contact needs to bounce: slower contacts come to rest. Unity's default is 2.
  double bounceThreshold = 2;

  /// The distance at which contacts start, both shapes' contact offsets together: Unity's default is 0.01 each.
  double contactOffset = 0.02;

  /// The fastest the solver pushes a body out of a collider it sank into, in units per second.
  double maxDepenetration = 10;

  /// The solver's rounds per step that push bodies out of what they sank into; one round without it follows.
  int iterations = 6;

  /// Called after a step for each body that started touching a collider.
  void Function(SphereBody body, Collider collider)? onContact;

  /// Called after a step for each body that entered a trigger.
  void Function(SphereBody body, Collider collider)? onTrigger;

  /// Steps the world every [seconds] of [game]'s time, as Unity's fixed update: a frame that spans several steps runs
  /// each one. Cancel the task to stop.
  Task attach(Game game, {double seconds = 0.02}) => game.every(seconds, () => step(seconds));

  /// Advances every body by [dt] seconds, then reports the contacts and triggers they entered.
  void step(double dt) {
    final contacts = <(SphereBody, Collider)>[];
    final triggers = <(SphereBody, Collider)>[];
    for (final body in bodies) {
      _advance(body, dt, contacts, triggers);
    }

    for (final (body, collider) in contacts) {
      onContact?.call(body, collider);
    }

    for (final (body, collider) in triggers) {
      onTrigger?.call(body, collider);
    }
  }

  void _advance(
    SphereBody body,
    double dt,
    List<(SphereBody, Collider)> contacts,
    List<(SphereBody, Collider)> triggers,
  ) {
    body.velocity.addScaledVector(gravity, dt);
    body._constrain();
    final found = <_Contact>[];
    final inside = <Collider>{};
    for (final c in colliders) {
      if (!c.trigger) {
        _contacts(body, c, found);
        continue;
      }

      if (!_overlaps(body, c)) {
        continue;
      }

      inside.add(c);
      if (!body._inside.contains(c)) {
        triggers.add((body, c));
      }
    }

    body._inside
      ..clear()
      ..addAll(inside);
    _solve(body, found, dt);

    // A contact that stayed speculative did not touch.
    final touching = {
      for (final c in found)
        if (c.separation <= 0 || c.normal > 0) c.collider,
    };
    for (final c in touching) {
      if (!body._touching.contains(c)) {
        contacts.add((body, c));
      }
    }

    body._touching
      ..clear()
      ..addAll(touching);
    body.object?.position.copy(body.position);
    body.object?.quaternion.copy(body.quaternion);
  }

  /// Adds [body]'s contacts with [c] to [out], at most one per direction.
  void _contacts(SphereBody body, Collider c, List<_Contact> out) {
    final r = body.radius + contactOffset;
    final px = body.position.x - c.position.x;
    final py = body.position.y - c.position.y;
    final pz = body.position.z - c.position.z;
    if (!_near(c, px, py, pz, r)) {
      return;
    }

    final start = out.length;
    final v = c.triangles;
    final closest = Float64List(3);
    for (var i = 0; i < v.length; i += 9) {
      _closest(v, i, px, py, pz, closest);
      final dx = px - closest[0], dy = py - closest[1], dz = pz - closest[2];
      final distance = math.sqrt(dx * dx + dy * dy + dz * dz);
      if (distance > r) {
        continue;
      }

      // Triangles are one-sided, as PhysX meshes are by default: a centre behind a triangle's plane makes no contact
      // with it, so thin parts, such as rods, do not pull a body through from their far side.
      final ax = v[i + 3] - v[i], ay = v[i + 4] - v[i + 1], az = v[i + 5] - v[i + 2];
      final bx = v[i + 6] - v[i], by = v[i + 7] - v[i + 1], bz = v[i + 8] - v[i + 2];
      final fx = ay * bz - az * by, fy = az * bx - ax * bz, fz = ax * by - ay * bx;
      if ((px - v[i]) * fx + (py - v[i + 1]) * fy + (pz - v[i + 2]) * fz < 0) {
        continue;
      }

      final normal = distance < 1e-9 ? Vector3(fx, fy, fz).normalize() : Vector3(dx, dy, dz).divideScalar(distance);

      // A body that cannot move along an axis is pushed only by the normal's part across the others.
      SphereBody._zero(normal, body.freezePosition);
      final free = normal.length();
      if (free < 1e-6) {
        continue;
      }

      _merge(
        out,
        start,
        _Contact(
          c,
          normal.divideScalar(free),
          (distance - body.radius) * free,
          body.material.bounceWith(c.material),
          body.material.frictionWith(c.material),
        ),
      );
    }
  }

  /// Whether a sphere of radius [r] at (px, py, pz), in [c]'s space, reaches [c]'s bounds.
  static bool _near(Collider c, double px, double py, double pz, double r) {
    if (px + r < c._min.x) {
      return false;
    }

    if (px - r > c._max.x) {
      return false;
    }

    if (py + r < c._min.y) {
      return false;
    }

    if (py - r > c._max.y) {
      return false;
    }

    if (pz + r < c._min.z) {
      return false;
    }

    return pz - r <= c._max.z;
  }

  /// Whether [body] overlaps the closed mesh [c]: it touches the surface, or its centre is inside.
  bool _overlaps(SphereBody body, Collider c) {
    final px = body.position.x - c.position.x;
    final py = body.position.y - c.position.y;
    final pz = body.position.z - c.position.z;
    if (!_near(c, px, py, pz, body.radius)) {
      return false;
    }

    final v = c.triangles;
    final closest = Float64List(3);
    var nearest = double.infinity;
    var inside = false;
    for (var i = 0; i < v.length; i += 9) {
      _closest(v, i, px, py, pz, closest);
      final dx = px - closest[0], dy = py - closest[1], dz = pz - closest[2];
      final distance = math.sqrt(dx * dx + dy * dy + dz * dz);
      if (distance >= nearest) {
        continue;
      }

      final ax = v[i + 3] - v[i], ay = v[i + 4] - v[i + 1], az = v[i + 5] - v[i + 2];
      final bx = v[i + 6] - v[i], by = v[i + 7] - v[i + 1], bz = v[i + 8] - v[i + 2];
      nearest = distance;
      inside = dx * (ay * bz - az * by) + dy * (az * bx - ax * bz) + dz * (ax * by - ay * bx) < 0;
    }

    if (inside) {
      return true;
    }

    return nearest <= body.radius;
  }

  /// Keeps one contact per direction: of contacts whose normals are within about 18 degrees, the deepest.
  static void _merge(List<_Contact> out, int start, _Contact contact) {
    for (var i = start; i < out.length; i++) {
      if (out[i].direction.dot(contact.direction) < 0.95) {
        continue;
      }

      if (contact.separation < out[i].separation) {
        out[i] = contact;
      }

      return;
    }

    out.add(contact);
  }

  /// The point of triangle [i] of [v] closest to (px, py, pz), into [out] (Ericson, Real-Time Collision Detection).
  static void _closest(Float64List v, int i, double px, double py, double pz, Float64List out) {
    final ax = v[i], ay = v[i + 1], az = v[i + 2];
    final abx = v[i + 3] - ax, aby = v[i + 4] - ay, abz = v[i + 5] - az;
    final acx = v[i + 6] - ax, acy = v[i + 7] - ay, acz = v[i + 8] - az;
    final apx = px - ax, apy = py - ay, apz = pz - az;
    final d1 = abx * apx + aby * apy + abz * apz;
    final d2 = acx * apx + acy * apy + acz * apz;
    if (d1 <= 0) {
      if (d2 <= 0) {
        _set(out, ax, ay, az);
        return;
      }
    }

    final bpx = px - v[i + 3], bpy = py - v[i + 4], bpz = pz - v[i + 5];
    final d3 = abx * bpx + aby * bpy + abz * bpz;
    final d4 = acx * bpx + acy * bpy + acz * bpz;
    if (d3 >= 0) {
      if (d4 <= d3) {
        _set(out, v[i + 3], v[i + 4], v[i + 5]);
        return;
      }
    }

    final vc = d1 * d4 - d3 * d2;
    if (vc <= 0) {
      if (d1 >= 0) {
        if (d3 <= 0) {
          final t = d1 / (d1 - d3);
          _set(out, ax + t * abx, ay + t * aby, az + t * abz);
          return;
        }
      }
    }

    final cpx = px - v[i + 6], cpy = py - v[i + 7], cpz = pz - v[i + 8];
    final d5 = abx * cpx + aby * cpy + abz * cpz;
    final d6 = acx * cpx + acy * cpy + acz * cpz;
    if (d6 >= 0) {
      if (d5 <= d6) {
        _set(out, v[i + 6], v[i + 7], v[i + 8]);
        return;
      }
    }

    final vb = d5 * d2 - d1 * d6;
    if (vb <= 0) {
      if (d2 >= 0) {
        if (d6 <= 0) {
          final t = d2 / (d2 - d6);
          _set(out, ax + t * acx, ay + t * acy, az + t * acz);
          return;
        }
      }
    }

    final va = d3 * d6 - d5 * d4;
    if (va <= 0) {
      if (d4 >= d3) {
        if (d5 >= d6) {
          final t = (d4 - d3) / ((d4 - d3) + (d5 - d6));
          final bx = v[i + 3], by = v[i + 4], bz = v[i + 5];
          _set(out, bx + t * (v[i + 6] - bx), by + t * (v[i + 7] - by), bz + t * (v[i + 8] - bz));
          return;
        }
      }
    }

    final denominator = 1 / (va + vb + vc);
    final s = vb * denominator;
    final t = vc * denominator;
    _set(out, ax + abx * s + acx * t, ay + aby * s + acy * t, az + abz * s + acz * t);
  }

  static void _set(Float64List out, double x, double y, double z) {
    out[0] = x;
    out[1] = y;
    out[2] = z;
  }

  /// Sequential impulses on [body]'s contacts, as PhysX's PGS solver runs them: [iterations] rounds with the push out
  /// of sunk contacts, after which the body moves, then one round without it, so pushing out moves the body but leaves
  /// it no speed. A contact that closes faster than [bounceThreshold] bounces at its combined bounce and is not pushed
  /// out.
  void _solve(SphereBody body, List<_Contact> contacts, double dt) {
    for (final c in contacts) {
      c.closing = body.velocity.dot(c.direction);
      c.bouncing = c.bounce > 0 && -c.closing > bounceThreshold && -c.closing > c.separation / dt;
    }

    for (var round = 0; round < iterations; round++) {
      _round(body, contacts, dt, true);
    }

    body.position.addScaledVector(body.velocity, dt);
    final turn = body.angularVelocity.length() * dt;
    if (turn > 0) {
      final axis = body.angularVelocity.clone().normalize();
      body.quaternion
        ..premultiply(Quaternion().setFromAxisAngle(axis, turn))
        ..normalize();
    }

    _round(body, contacts, dt, false);
  }

  void _round(SphereBody body, List<_Contact> contacts, double dt, bool biased) {
    final m = body.mass;
    final r = body.radius;
    final inertia = body.inertia;

    // The effective mass of an impulse along the surface, which turns the body too; PhysX solves friction at 0.8 of
    // it.
    final tangential = 0.8 / (1 / m + r * r / inertia);
    for (final c in contacts) {
      final n = c.direction;
      double target;
      if (c.bouncing) {
        target = -c.bounce * c.closing;
      } else {
        target = -math.max(-maxDepenetration, c.separation * 0.8 / dt);
        if (!biased) {
          target = math.min(target, 0);
        }
      }

      final total = math.max(c.normal + (target - body.velocity.dot(n)) * m, 0.0);
      body.velocity.addScaledVector(n, (total - c.normal) / m);
      c.normal = total;
      body._constrain();

      // The contact point's velocity along the surface, at -r along the normal.
      final arm = n.clone().multiplyScalar(-r);
      final slip = body.velocity.clone().add(Vector3().crossVectors(body.angularVelocity, arm));
      slip.addScaledVector(n, -slip.dot(n));
      final accumulated = c.tangent.clone().addScaledVector(slip, -tangential);
      accumulated.addScaledVector(n, -accumulated.dot(n));
      final limit = c.friction * c.normal;
      if (accumulated.length() > limit) {
        accumulated.setLength(limit);
      }

      final impulse = accumulated.clone().sub(c.tangent);
      c.tangent.copy(accumulated);
      body.velocity.addScaledVector(impulse, 1 / m);
      body.angularVelocity.addScaledVector(Vector3().crossVectors(arm, impulse), 1 / inertia);
      body._constrain();
    }
  }
}

/// One point where a body touches a collider: its [direction] points from the collider to the body.
class _Contact {
  _Contact(this.collider, this.direction, this.separation, this.bounce, this.friction);

  final Collider collider;

  final Vector3 direction;

  final double separation;

  final double bounce;

  final double friction;

  // The normal velocity the contact closed with, before this step's impulses, and whether it bounces.
  double closing = 0;

  bool bouncing = false;

  // The impulses accumulated this step: along the normal, and along the surface.
  double normal = 0;

  final Vector3 tangent = Vector3();
}
