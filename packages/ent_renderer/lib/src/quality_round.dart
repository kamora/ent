// The test round EntView runs before play with GpuRenderer.autoQuality on: real frames, timed as the player gets them.

import 'quality.dart';

/// Picks a quality from the time between frames: the frames are drawn at [level], [Quality.medium] first and, if it
/// fits a frame at [fps] frames per second, [Quality.high]; the highest that fits is chosen, else [Quality.low]. At
/// each level the first [warm] frames, which prepare its shaders, are not counted; of the next [count], the median
/// decides, and the round moves on once it is certain.
class QualityRound {
  /// A round that fits frames to [fps] frames per second.
  QualityRound({double fps = 30, this.warm = 2, this.count = 5}) : _budget = Duration(microseconds: 1000000 ~/ fps);

  /// How many frames at a level are not counted.
  final int warm;

  /// How many frames at a level decide it.
  final int count;

  final Duration _budget;

  /// The level the next frame is drawn at.
  Quality level = Quality.medium;

  // The start of the last frame at this level, how many frames it has had, and how many fit and did not.
  Duration? _last;

  int _frames = 0;

  int _under = 0;

  int _over = 0;

  /// Takes the frame starting at [time], to be drawn at [level]; the time since the frame before measures that one.
  /// Returns the chosen quality once the round is over, else null.
  Quality? frame(Duration time) {
    final last = _last;
    _last = time;
    _frames++;

    if (last == null) {
      return null;
    }

    // The frame before is the (_frames - 1)th at this level: the first [warm] are not counted.
    if (_frames <= warm + 1) {
      return null;
    }

    if (time - last <= _budget) {
      _under++;
    } else {
      _over++;
    }

    if (_under > count ~/ 2) {
      return _fits(time);
    }

    if (_over >= count - count ~/ 2) {
      return _misses();
    }

    return null;
  }

  /// Forgets the last frame's start, so a pause in the frames is not timed as one.
  void pause() {
    _last = null;
    _frames = 0;
  }

  // The level fits: high is chosen, medium moves the round on to high, whose first frame starts at [time].
  Quality? _fits(Duration time) {
    if (level == Quality.high) {
      return Quality.high;
    }

    level = Quality.high;
    _last = time;
    _frames = 1;
    _under = 0;
    _over = 0;
    return null;
  }

  // The level does not fit: the one below is chosen.
  Quality _misses() {
    if (level == Quality.high) {
      return Quality.medium;
    }

    return Quality.low;
  }
}
