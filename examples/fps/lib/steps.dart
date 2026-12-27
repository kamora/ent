// A body's sounds. Footsteps: its walking or running recording looped while it moves on the ground, played faster or
// slower with its speed, and silent while it stands, is in the air, or the game holds still. Breathing, the player's: a
// slow breath every few seconds, or panting while it runs.

import 'dart:math' as math;

import 'package:ent_flutter/ent_flutter.dart';

import 'walker.dart';

/// The footsteps of [body], heard through [sound]: on the camera for the player, from where it walks for a creature.
class Steps {
  /// Steps that sound [walking] below [hurry] metres a second and [running] above it; the recordings go at [walkPace]
  /// and [runPace] metres a second, the shared ones at [walk] and [run].
  Steps(
    this.body,
    this.sound,
    this.walking,
    this.running, {
    required this.hurry,
    this.walkPace = walk,
    this.runPace = run,
  }) {
    sound.setLoop(true);
  }

  final Walker body;
  final Sound sound;
  final AudioBuffer walking;
  final AudioBuffer running;
  final double hurry;
  final double walkPace;
  final double runPace;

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

    // Moving at all, the zombie's slow drift too, it steps; standing, it does not.
    if (on && body.grounded && speed > 0.2) {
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
      sound.setPlaybackRate((speed / (hurrying ? runPace : walkPace)).clamp(slowest, fastest));
    }
  }
}

/// The player's breathing, heard through [sound] on the camera: a slow [breath] every few seconds, or [panting],
/// looped, while it runs.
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

/// The player's heartbeat, heard through [sound] on the camera: [beat], looped, once they are [from] wounded, at
/// [quiet] of its loudness then, growing as the wounds do to all of it at [full]; each change of loudness glides in
/// over about a second.
class Heartbeat {
  Heartbeat(this.sound, this.beat);

  final Sound sound;
  final AudioBuffer beat;

  /// How wounded the player is when it starts, and when it is at its loudest, as shares of their health.
  static const from = 0.2;
  static const full = 0.9;

  /// How loud it is when it starts, as a share of its full loudness.
  static const quiet = 0.3;

  double _volume = 0;

  /// How loud it plays now, as a share of its full loudness.
  double get volume => _volume;

  /// Beats on by [delta] seconds for a player [wounded] by that share of their health, and not at all unless [on].
  void update(double delta, {required bool on, required double wounded}) {
    if (!on) {
      _stop();
      return;
    }

    if (wounded < from) {
      _stop();
      return;
    }

    if (!sound.isPlaying) {
      _volume = quiet;
      sound
        ..setBuffer(beat)
        ..setLoop(true)
        ..setVolume(_volume)
        ..play();
    }

    // Towards its loudness for these wounds: [quiet] at [from], all of it at [full] and beyond.
    _volume +=
        (quiet + (1 - quiet) * ((wounded - from) / (full - from)).clamp(0.0, 1.0) - _volume) * math.min(1, 3 * delta);
    sound.setVolume(_volume);
  }

  void _stop() {
    if (sound.isPlaying) {
      sound.stop();
    }

    _volume = 0;
  }
}
