import 'dart:math' as math;

import 'package:ent_flutter/ent_flutter.dart';

import 'collision.dart';
import 'walker.dart';

/// Someone walking the level in first person: a [Walker] that runs and jumps, with the camera at its eyes.
class Player {
  Player(Collision collision, this.camera) : body = Walker(collision) {
    camera.rotation.order = 'YXZ';
  }

  final Walker body;

  final PerspectiveCamera camera;

  /// How high its eyes are, in metres.
  static const eyes = 1.62;

  /// Walking and running speeds, in metres a second, and the speed a jump starts with.
  static const walk = 4.2;
  static const run = 7.0;
  static const jumpSpeed = 5.4;

  /// Where it faces, around the vertical, and how far up or down it looks, in radians.
  double yaw = 0;
  double pitch = 0;

  // Where it starts, to come back to after a fall off the level.
  final Vector3 _start = Vector3();

  double _startYaw = 0;

  /// Where the feet are.
  Vector3 get position => body.position;

  bool get grounded => body.grounded;

  /// Where the eyes are.
  Vector3 get eye => position.clone()..y += eyes;

  /// Puts it at [at], facing [facing], and remembers that as where to come back to.
  void place(Vector3 at, double facing) {
    position.copy(at);
    _start.copy(at);
    yaw = facing;
    _startYaw = facing;
    pitch = 0;
    body.velocity.setScalar(0);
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

    if (jump && body.grounded) {
      body
        ..velocity.y = jumpSpeed
        ..grounded = false;
    }

    body.step(delta, wish..multiplyScalar(running ? run : walk));

    // Fallen off the level: back to the start.
    if (position.y < -30) {
      place(_start, _startYaw);
    }

    _see();
  }

  void _see() {
    camera.position.copy(eye);
    camera.rotation.set(pitch, yaw, 0);
  }
}
