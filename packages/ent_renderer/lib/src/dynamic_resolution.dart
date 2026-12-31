// Dynamic resolution, as EntView runs it with GpuRenderer.dynamicResolution on: the render scale follows the time
// between frames, down when they run late, back up while they keep in time.

/// Moves the render scale by the time between frames, to keep them within [budget]: down a [step] at a time while they
/// run late, up a step after they keep in time for a while. It goes by the mean time of the latest [window] frames
/// but their slowest [hitches], so a hitch now and then moves nothing, while frames that often miss the screen's
/// refresh do. The screen holds frames to its rate, so whether a higher scale fits is only known by trying it: a step
/// up that made frames late doubles the wait before the next try, up to [longest], and the wait comes back down while
/// a scale holds.
class DynamicResolution {
  /// A scale that keeps frames within [fps] frames a second.
  DynamicResolution({double fps = 60}) : budget = 1 / fps;

  /// The time a frame may take, in seconds.
  final double budget;

  /// How far each change moves the scale.
  static const step = 0.05;

  /// How long, in seconds, after a change the scale holds at least, and how long frames must keep in time before it
  /// tries a step up: [shortest] at first, doubling after a failed try, up to [longest].
  static const settle = 0.5;
  static const shortest = 2.0;
  static const longest = 16.0;

  // Gaps longer than this, in seconds, are pauses, such as a hidden window, not slow frames.
  static const _pause = 0.25;

  /// How many of the latest frames decide, and how many of their slowest are left out.
  static const window = 15;
  static const hitches = 2;

  /// How far over the [budget] those frames may run, on the mean, before the scale steps down, and how far at most
  /// for it to try a step up: a frame that misses the screen's refresh among the latest counted adds about a 13th.
  static const late = 1.07;
  static const inTime = 1.03;

  // The times of the latest frames, the start of the last one, the time since the last change, how long frames have
  // kept in time, the wait before a step up, and whether the last change was one.
  final List<double> _gaps = [];
  Duration? _last;
  double _since = 0;
  double _steady = 0;
  double _patience = shortest;
  bool _rose = false;

  /// Takes the frame starting at [time], drawn at [scale]; returns the scale the next frames should be drawn at, from
  /// [lowest] to 1, or null to keep it.
  double? frame(Duration time, double scale, double lowest) {
    final last = _last;
    _last = time;

    if (last == null) {
      return null;
    }

    final gap = (time - last).inMicroseconds / 1e6;

    if (gap > _pause) {
      return null;
    }

    // The frames while a change settles say nothing about the new scale; the window fills with those after.
    _since += gap;

    if (_since < settle) {
      return null;
    }

    _gaps.add(gap);

    if (_gaps.length > window) {
      _gaps.removeAt(0);
    }

    if (_gaps.length < window) {
      return null;
    }

    final sorted = [..._gaps]..sort();
    final kept = sorted.sublist(0, sorted.length - hitches);
    final typical = kept.reduce((a, b) => a + b) / kept.length;

    if (typical > budget * late) {
      _steady = 0;

      // A step up that frames could not keep to: wait longer before the next.
      if (_rose) {
        _patience = (_patience * 2).clamp(shortest, longest);
      }

      return _change(scale - step, scale, lowest, rose: false);
    }

    if (typical > budget * inTime) {
      return null;
    }

    _steady += gap;

    if (_steady < _patience) {
      return null;
    }

    _steady = 0;
    _patience = (_patience / 2).clamp(shortest, longest);
    return _change(scale + step, scale, lowest, rose: true);
  }

  // [to], snapped to the step and kept within [lowest] and 1; null when that is [scale] itself.
  double? _change(double to, double scale, double lowest, {required bool rose}) {
    final snapped = ((to / step).round() * step).clamp(lowest, 1.0);

    if ((snapped - scale).abs() < step / 2) {
      return null;
    }

    // The frames before the change say nothing about the new scale.
    _since = 0;
    _gaps.clear();
    _rose = rose;
    return snapped;
  }

  /// Starts over, as after the scale was set by hand or dynamic scaling was turned on.
  void reset() {
    _gaps.clear();
    _last = null;
    _since = 0;
    _steady = 0;
    _patience = shortest;
    _rose = false;
  }
}
