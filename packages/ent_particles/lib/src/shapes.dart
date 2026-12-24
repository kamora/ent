part of '../ent_particles.dart';

/// Where a particle starts and which way it heads, in the system's space: [emit] sets both, the direction a unit
/// vector. Shapes are laid out as Unity's are, mirrored into Ent's space: what Unity emits along +z goes along -z.
abstract class EmitterShape {
  EmitterShape();

  /// The shape's own place in the system: Unity's shape position, rotation and scale.
  final Vector3 position = Vector3();

  final Quaternion quaternion = Quaternion();

  final Vector3 scale = Vector3(1, 1, 1);

  /// How far each direction turns toward a random one, and toward straight out from the shape's centre, from 0 to 1.
  double randomDirection = 0;

  double sphericalDirection = 0;

  /// Sets [position] and [direction] of a new particle, in the system's space.
  void emit(math.Random random, Vector3 at, Vector3 direction) {
    place(random, at, direction);
    at.multiply(scale).applyQuaternion(quaternion).add(position);
    direction.multiply(scale).applyQuaternion(quaternion).normalize();
    if (sphericalDirection > 0) {
      direction.lerp(_out.copy(at).sub(position).normalize(), sphericalDirection).normalize();
    }

    if (randomDirection > 0) {
      direction.lerp(_unit(random, _out), randomDirection).normalize();
    }
  }

  /// The shape's own placement, before its transform: a point and a unit direction.
  void place(math.Random random, Vector3 at, Vector3 direction);

  static final _out = Vector3();

  /// A uniformly random unit vector.
  static Vector3 _unit(math.Random random, Vector3 out) {
    final z = random.nextDouble() * 2 - 1;
    final a = random.nextDouble() * 2 * math.pi;
    final r = math.sqrt(1 - z * z);
    return out.set(r * math.cos(a), r * math.sin(a), z);
  }

  /// A distance out to [radius] from a centre with [thickness] of it filled (0 the rim only, 1 all of it), uniform over
  /// a [dimensions]-dimensional area or volume.
  static double _radius(math.Random random, double radius, double thickness, int dimensions) {
    final inner = math.pow(1 - thickness, dimensions).toDouble();
    return radius * math.pow(inner + (1 - inner) * random.nextDouble(), 1 / dimensions).toDouble();
  }
}

/// Every particle from the centre, heading along -z: a system without a shape.
class PointEmitter extends EmitterShape {
  @override
  void place(math.Random random, Vector3 at, Vector3 direction) {
    at.set(0, 0, 0);
    direction.set(0, 0, -1);
  }
}

/// A ball of [radius], with [thickness] of it emitting (0 the surface, 1 the whole), heading straight out; [arc] is
/// the part of each turn about z it covers, in degrees.
class SphereEmitter extends EmitterShape {
  SphereEmitter({this.radius = 1, this.thickness = 1, this.arc = 360});

  double radius;

  double thickness;

  double arc;

  @override
  void place(math.Random random, Vector3 at, Vector3 direction) {
    final z = random.nextDouble() * 2 - 1;
    final a = random.nextDouble() * arc * math.pi / 180;
    final r = math.sqrt(1 - z * z);
    direction.set(r * math.cos(a), r * math.sin(a), z);
    at.copy(direction).multiplyScalar(EmitterShape._radius(random, radius, thickness, 3));
  }
}

/// The half of a [SphereEmitter] toward -z, Unity's hemisphere toward +z.
class HemisphereEmitter extends SphereEmitter {
  HemisphereEmitter({super.radius, super.thickness, super.arc});

  @override
  void place(math.Random random, Vector3 at, Vector3 direction) {
    super.place(random, at, direction);
    at.z = -at.z.abs();
    direction.z = -direction.z.abs();
  }
}

/// A disc of [radius] in the xy plane, with [thickness] of it emitting, heading straight out in the plane.
class CircleEmitter extends EmitterShape {
  CircleEmitter({this.radius = 1, this.thickness = 1, this.arc = 360});

  double radius;

  double thickness;

  double arc;

  @override
  void place(math.Random random, Vector3 at, Vector3 direction) {
    final a = random.nextDouble() * arc * math.pi / 180;
    direction.set(math.cos(a), math.sin(a), 0);
    at.copy(direction).multiplyScalar(EmitterShape._radius(random, radius, thickness, 2));
  }
}

/// A cone's base of [radius] in the xy plane, particles heading along -z and out by up to [angle] degrees at the
/// rim; a [volume] cone also starts them anywhere up to [length] along their way.
class ConeEmitter extends EmitterShape {
  ConeEmitter({
    this.radius = 1,
    this.thickness = 1,
    this.arc = 360,
    this.angle = 25,
    this.length = 5,
    this.volume = false,
  });

  double radius;

  double thickness;

  double arc;

  double angle;

  double length;

  bool volume;

  @override
  void place(math.Random random, Vector3 at, Vector3 direction) {
    final a = random.nextDouble() * arc * math.pi / 180;
    final r = EmitterShape._radius(random, radius, thickness, 2);
    final spread = math.sin(angle * math.pi / 180) * (radius > 0 ? r / radius : random.nextDouble());
    at.set(r * math.cos(a), r * math.sin(a), 0);
    direction.set(spread * math.cos(a), spread * math.sin(a), -math.sqrt(1 - spread * spread));
    if (volume) {
      at.addScaledVector(direction, length * random.nextDouble());
    }
  }
}

/// A unit box (scaled by [scale]) emitting from its volume, its faces or its edges, particles heading along -z.
class BoxEmitter extends EmitterShape {
  BoxEmitter({this.emitFrom = 'volume'});

  /// 'volume', 'shell' or 'edge'.
  String emitFrom;

  @override
  void place(math.Random random, Vector3 at, Vector3 direction) {
    at.set(random.nextDouble() - 0.5, random.nextDouble() - 0.5, random.nextDouble() - 0.5);
    final axes = emitFrom == 'edge' ? 2 : (emitFrom == 'shell' ? 1 : 0);
    for (var i = 0; i < axes; i++) {
      final axis = random.nextInt(3);
      at.setComponent(axis, random.nextBool() ? 0.5 : -0.5);
    }

    direction.set(0, 0, -1);
  }
}

/// A line of [radius] each way along x, particles heading along +y.
class EdgeEmitter extends EmitterShape {
  EdgeEmitter({this.radius = 1});

  double radius;

  @override
  void place(math.Random random, Vector3 at, Vector3 direction) {
    at.set((random.nextDouble() * 2 - 1) * radius, 0, 0);
    direction.set(0, 1, 0);
  }
}

/// A unit rectangle in the xy plane (scaled by [scale]), particles heading along -z.
class RectangleEmitter extends EmitterShape {
  @override
  void place(math.Random random, Vector3 at, Vector3 direction) {
    at.set(random.nextDouble() - 0.5, random.nextDouble() - 0.5, 0);
    direction.set(0, 0, -1);
  }
}

/// A ring of [radius] in the xy plane whose tube of [donutRadius] emits, with [thickness] of the tube filled,
/// heading straight out from the tube's centre line.
class DonutEmitter extends EmitterShape {
  DonutEmitter({this.radius = 1, this.donutRadius = 0.2, this.thickness = 1, this.arc = 360});

  double radius;

  double donutRadius;

  double thickness;

  double arc;

  @override
  void place(math.Random random, Vector3 at, Vector3 direction) {
    final a = random.nextDouble() * arc * math.pi / 180;
    final b = random.nextDouble() * 2 * math.pi;
    final r = EmitterShape._radius(random, donutRadius, thickness, 2);
    direction.set(math.cos(b) * math.cos(a), math.cos(b) * math.sin(a), math.sin(b));
    at.set(radius * math.cos(a), radius * math.sin(a), 0).addScaledVector(direction, r);
  }
}
