import 'dart:math' as math;

import 'package:ent_flutter/ent_flutter.dart';

import 'collision.dart';

/// Someone walking the level in first person: a capsule that runs, jumps and falls, stopped by the level's triangles,
/// with the camera at its eyes.
class Player {
  Player(this.collision, this.camera) {
    camera.rotation.order = 'YXZ';
  }

  final Collision collision;

  final PerspectiveCamera camera;

  /// The capsule's radius and height, and how high its eyes are, in metres.
  static const radius = 0.35;
  static const height = 1.8;
  static const eyes = 1.62;

  /// Walking and running speeds, in metres a second; the speed a jump starts with; the pull down, in metres a second
  /// squared.
  static const walk = 4.2;
  static const run = 7.0;
  static const jumpSpeed = 5.4;
  static const gravity = 18.0;

  /// Where the feet are.
  final Vector3 position = Vector3();

  final Vector3 velocity = Vector3();

  /// Where it faces, around the vertical, and how far up or down it looks, in radians.
  double yaw = 0;
  double pitch = 0;

  /// Whether it stands on something.
  bool grounded = false;

  // Where it last stood, to come back to after a fall off the level.
  final Vector3 _start = Vector3();

  double _startYaw = 0;

  /// Puts it at [at], facing [facing], and remembers that as where to come back to.
  void place(Vector3 at, double facing) {
    position.copy(at);
    _start.copy(at);
    yaw = facing;
    _startYaw = facing;
    pitch = 0;
    velocity.setScalar(0);
    _see();
  }

  /// Turns the view by a mouse move of [dx] and [dy] points.
  void look(double dx, double dy) {
    yaw -= dx * 0.0025;
    pitch = (pitch - dy * 0.0025).clamp(-1.5, 1.5);
    _see();
  }

  /// Moves on by [delta] seconds: [forward] and [side] (each -1 to 1) walk it where it faces, faster when [running];
  /// [jump] makes it jump if it stands on something.
  void step(double delta, double forward, double side, {bool jump = false, bool running = false}) {
    // Forward is where it faces, along the ground.
    final wish = Vector3(
      -math.sin(yaw) * forward + math.cos(yaw) * side,
      0,
      -math.cos(yaw) * forward - math.sin(yaw) * side,
    );

    if (wish.length() > 1) {
      wish.normalize();
    }

    wish.multiplyScalar(running ? run : walk);

    if (jump && grounded) {
      velocity.y = jumpSpeed;
      grounded = false;
    }

    // Short steps, so it never passes through a thin wall in one.
    final steps = math.max(1, (delta * 120).ceil());
    final h = delta / steps;

    for (var k = 0; k < steps; k++) {
      // On the ground it takes the wanted speed almost at once; in the air it can only steer a little.
      final grip = grounded ? math.min(1.0, 14 * h) : math.min(1.0, 2 * h);
      velocity
        ..x += (wish.x - velocity.x) * grip
        ..z += (wish.z - velocity.z) * grip
        ..y -= gravity * h;
      position.addScaledVector(velocity, h);
      _settle();
    }

    // Fallen off the level: back to the start.
    if (position.y < -30) {
      place(_start, _startYaw);
    }

    _see();
  }

  // Pushes the capsule out of the level, a few contacts at most, and finds whether it stands on something.
  void _settle() {
    grounded = false;

    for (var k = 0; k < 4; k++) {
      final found = collision.contact(position.clone()..y += radius, position.clone()..y += height - radius, radius);

      if (found == null) {
        return;
      }

      final normal = found.normal;

      // Ground: straight up, so it does not slide down slopes it stands on.
      if (normal.y > 0.6) {
        grounded = true;
        position.y += found.depth / normal.y;
      } else {
        position.addScaledVector(normal, found.depth);
      }

      final into = velocity.dot(normal);

      if (into < 0) {
        velocity.addScaledVector(normal, -into);
      }
    }
  }

  void _see() {
    camera.position.set(position.x, position.y + eyes, position.z);
    camera.rotation.set(pitch, yaw, 0);
  }
}
