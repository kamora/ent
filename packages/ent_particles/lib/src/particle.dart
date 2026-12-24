part of '../ent_particles.dart';

/// One particle, in its system's space (or in world space for a world-space system).
class Particle {
  final Vector3 position = Vector3();

  /// Its own velocity, which start speed, gravity and limits act on, in units per second.
  final Vector3 velocity = Vector3();

  /// The velocity behaviours add each frame without keeping it, as Unity's velocity over lifetime does.
  final Vector3 animated = Vector3();

  /// Seconds lived, and seconds to live.
  double age = 0;

  double life = 1;

  /// Its size along x, y and z as it started, and as it is now.
  final Vector3 startSize = Vector3(1, 1, 1);

  final Vector3 size = Vector3(1, 1, 1);

  /// Its turn about the view axis (about z for a mesh), in radians, counter-clockwise.
  double rotation = 0;

  /// A mesh's turns about x and y, in radians, after its turn about z, as Unity's 3D rotation.
  double rotationX = 0;

  double rotationY = 0;

  /// Its color as it started, and as it is now, RGBA.
  final Vector4 startColor = Vector4(1, 1, 1, 1);

  final Vector4 color = Vector4(1, 1, 1, 1);

  /// Its texture sheet frame.
  double frame = 0;

  /// Randoms drawn once for the particle, so a behaviour's range holds through its life, as Unity's do.
  final Float64List randoms = Float64List(4);

  /// Its age as a part of its life, from 0 to 1.
  double get t => life > 0 ? math.min(age / life, 1) : 1;
}
