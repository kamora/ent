part of '../ent_physics.dart';

/// An axis of world space, for a body's constraints.
enum Axis { x, y, z }

/// A dynamic sphere, as a Unity Rigidbody with a SphereCollider.
class SphereBody {
  SphereBody(this.radius, {this.mass = 1, this.material = PhysicsMaterial.standard, this.object});

  final double radius;

  final double mass;

  final PhysicsMaterial material;

  /// Where its centre is.
  final Vector3 position = Vector3();

  /// In units per second.
  final Vector3 velocity = Vector3();

  /// About its centre, in radians per second, along the axis it turns about (right-handed).
  final Vector3 angularVelocity = Vector3();

  /// Its turn, from [angularVelocity].
  final Quaternion quaternion = Quaternion();

  /// The axes it does not move along, as Unity's RigidbodyConstraints.FreezePosition: a body moving in a plane
  /// freezes the axis across it.
  Set<Axis> freezePosition = const {};

  /// The axes it does not turn about, as Unity's RigidbodyConstraints.FreezeRotation.
  Set<Axis> freezeRotation = const {};

  /// The object the world moves to the body after each step, if any: its position and quaternion become the body's.
  Object3D? object;

  /// What the app hangs on it.
  Object? userData;

  /// A solid sphere's moment of inertia.
  double get inertia => 0.4 * mass * radius * radius;

  // The colliders it touched and the triggers it was in after the last step, to report each one on entering.
  final Set<Collider> _touching = {};

  final Set<Collider> _inside = {};

  /// Forgets what it touched, so the next touch of each collider reports again, as after placing it somewhere new.
  void reset() {
    _touching.clear();
    _inside.clear();
  }

  void _constrain() {
    _zero(velocity, freezePosition);
    _zero(angularVelocity, freezeRotation);
  }

  static void _zero(Vector3 v, Set<Axis> axes) {
    for (final axis in axes) {
      switch (axis) {
        case Axis.x:
          v.x = 0;
        case Axis.y:
          v.y = 0;
        case Axis.z:
          v.z = 0;
      }
    }
  }
}
