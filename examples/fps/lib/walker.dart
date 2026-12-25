import 'dart:math' as math;

import 'package:ent_flutter/ent_flutter.dart';

import 'collision.dart';

/// A capsule standing upright that walks, jumps and falls, pushed out of the level's triangles: the player's body, and
/// each creature's.
class Walker {
  Walker(this.collision, {this.radius = 0.35, this.height = 1.8});

  final Collision collision;

  /// The capsule's radius and height, in metres.
  final double radius;
  final double height;

  /// The pull down, in metres a second squared.
  static const gravity = 18.0;

  /// Where the feet are.
  final Vector3 position = Vector3();

  final Vector3 velocity = Vector3();

  /// Whether it stands on something.
  bool grounded = false;

  /// Moves on by [delta] seconds towards the horizontal velocity [wish], in metres a second: on the ground it takes it
  /// almost at once, in the air it can only steer a little.
  void step(double delta, Vector3 wish) {
    // Short steps, so it never passes through a thin wall in one.
    final steps = math.max(1, (delta * 120).ceil());
    final h = delta / steps;

    for (var k = 0; k < steps; k++) {
      final grip = grounded ? math.min(1.0, 14 * h) : math.min(1.0, 2 * h);
      velocity
        ..x += (wish.x - velocity.x) * grip
        ..z += (wish.z - velocity.z) * grip
        ..y -= gravity * h;
      position.addScaledVector(velocity, h);
      _settle();
    }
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
}
