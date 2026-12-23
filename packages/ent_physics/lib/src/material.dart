part of '../ent_physics.dart';

/// How two materials' values combine, as Unity's PhysicMaterialCombine: when the two materials name different modes,
/// the later one in this list wins.
enum PhysicsCombine { average, minimum, multiply, maximum }

/// The bounce and friction of a surface, as a Unity PhysicMaterial. Its static friction is its [friction].
class PhysicsMaterial {
  const PhysicsMaterial({
    this.bounce = 0,
    this.friction = 0.6,
    this.bounceCombine = PhysicsCombine.average,
    this.frictionCombine = PhysicsCombine.average,
  });

  /// Unity's default material, on bodies and colliders that name none.
  static const standard = PhysicsMaterial();

  /// How much of its approach speed a contact keeps when it bounces, from 0 to 1.
  final double bounce;

  /// The friction coefficient.
  final double friction;

  final PhysicsCombine bounceCombine;

  final PhysicsCombine frictionCombine;

  /// The bounce of a contact between this material and [other].
  double bounceWith(PhysicsMaterial other) => _combine(bounce, other.bounce, bounceCombine, other.bounceCombine);

  /// The friction of a contact between this material and [other].
  double frictionWith(PhysicsMaterial other) {
    return _combine(friction, other.friction, frictionCombine, other.frictionCombine);
  }

  static double _combine(double a, double b, PhysicsCombine x, PhysicsCombine y) {
    switch (PhysicsCombine.values[math.max(x.index, y.index)]) {
      case PhysicsCombine.average:
        return (a + b) / 2;
      case PhysicsCombine.minimum:
        return math.min(a, b);
      case PhysicsCombine.multiply:
        return a * b;
      case PhysicsCombine.maximum:
        return math.max(a, b);
    }
  }
}
