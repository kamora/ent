// A body's sounds. Footsteps: its walking or running recording looped while it moves on the ground, played faster or
// slower with its speed, and silent while it stands, is in the air, or the game holds still. Breathing, the player's: a
// slow breath every few seconds, or panting while it runs.

import 'dart:math' as math;

import 'package:ent_flutter/ent_flutter.dart';

import 'walker.dart';

/// The footsteps of [body], heard through [sound]: on the camera for the player, from where it walks for a creature.
class Steps {
  /// Steps that sound [walking] below [hurry] metres a second and [running] above it.
  Steps(this.body, this.sound, this.walking, this.running, {required this.hurry}) {
    sound.setLoop(true);
  }

  final Walker body;
  final Sound sound;
  final AudioBuffer walking;
  final AudioBuffer running;
  final double hurry;

  /// How fast the recordings go, in metres a second: the walk a step every 0.54 seconds, the run every 0.33.
  static const walk = 1.6;
  static const run = 4.5;

  /// The slowest and fastest they are played, against their own pace.
  static const slowest = 0.75;
  static const fastest = 1.5;

  AudioBuffer? _playing;

  /// The recording playing now, if any.
  AudioBuffer? get playing => _playing;

  /// How fast [body] moves along the ground, in metres a second.
  double get speed => math.sqrt(body.velocity.x * body.velocity.x + body.velocity.z * body.velocity.z);

  /// Plays the right recording at the right pace for how [body] moves now, or nothing unless [on].
  void update({required bool on}) {
    final hurrying = speed > hurry;
    AudioBuffer? wanted;

    if (on && body.grounded && speed > 0.4) {
      wanted = hurrying ? running : walking;
    }

    if (wanted != _playing) {
      if (sound.isPlaying) {
        sound.stop();
      }

      if (wanted != null) {
        sound
          ..setBuffer(wanted)
          ..play();
      }

      _playing = wanted;
    }

    if (wanted != null) {
      sound.setPlaybackRate((speed / (hurrying ? run : walk)).clamp(slowest, fastest));
    }
  }
}

/// The player's breathing, heard through [sound] on the camera: a slow [breath] every few seconds, or [panting], looped,
/// while it runs.
class Breathing {
  Breathing(this.sound, this.breath, this.panting);

  final Sound sound;
  final AudioBuffer breath;
  final AudioBuffer panting;

  /// Seconds from one slow breath to the next.
  static const every = 3.2;

  double _since = every;
  bool _panting = false;
  int _breaths = 0;

  /// Whether it pants now.
  bool get isPanting => _panting;

  /// How many slow breaths it has taken.
  int get breaths => _breaths;

  /// Breathes on by [delta] seconds: panting while [running], slowly otherwise, and not at all unless [on].
  void update(double delta, {required bool on, required bool running}) {
    if (!on) {
      if (sound.isPlaying) {
        sound.stop();
      }

      _panting = false;
      _since = every;
      return;
    }

    if (running != _panting) {
      if (sound.isPlaying) {
        sound.stop();
      }

      if (running) {
        sound
          ..setBuffer(panting)
          ..setLoop(true)
          ..play();
      }

      // Done running, the next slow breath comes a second later.
      sound.setLoop(running);
      _since = every - 1;
      _panting = running;
    }

    if (_panting) {
      return;
    }

    _since += delta;
    if (_since < every) {
      return;
    }

    _since = 0;
    _breaths++;
    if (sound.isPlaying) {
      sound.stop();
    }

    sound
      ..setBuffer(breath)
      ..play();
  }
}
