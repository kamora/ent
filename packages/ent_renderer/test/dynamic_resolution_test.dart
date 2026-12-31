// Dynamic resolution without a GPU: how the render scale follows the time between frames.

import 'package:ent_renderer/src/dynamic_resolution.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Runs [seconds] of frames [gap] seconds apart through [scaler] from [time], starting at [scale]; gives the scale
  // and the time it ends at, and each change on the way.
  (double, Duration) run(
    DynamicResolution scaler,
    double scale,
    double gap,
    double seconds,
    Duration time, [
    List<double>? changes,
  ]) {
    var now = time;
    for (var t = 0.0; t < seconds; t += gap) {
      now += Duration(microseconds: (gap * 1e6).round());
      final next = scaler.frame(now, scale, 0.5);
      if (next != null) {
        scale = next;
        changes?.add(next);
      }
    }

    return (scale, now);
  }

  test('frames in time leave the whole frame alone', () {
    final (scale, _) = run(DynamicResolution(), 1, 1 / 60, 30, Duration.zero);
    expect(scale, 1);
  });

  test('late frames step the scale down to the lowest, and no further', () {
    final changes = <double>[];
    final (scale, _) = run(DynamicResolution(), 1, 1 / 30, 10, Duration.zero, changes);
    expect(scale, 0.5);
    expect(changes.first, closeTo(0.95, 1e-9));
    expect(changes, hasLength(10), reason: 'from 1 to 0.5 in steps of 0.05');
  });

  test('frames that keep in time again bring the scale back up to 1', () {
    final scaler = DynamicResolution();
    final (low, time) = run(scaler, 1, 1 / 30, 10, Duration.zero);
    expect(low, 0.5);
    final (scale, _) = run(scaler, low, 1 / 60, 40, time);
    expect(scale, 1);
  });

  test('a step up that frames cannot keep to waits twice as long before the next try', () {
    final scaler = DynamicResolution();
    final changes = <double>[];

    // In time at 0.8 until it tries 0.85; late there, it steps back; in time again, it waits 4 s, not 2, to try again
    // (each after the settle and a window of frames).
    var (scale, time) = run(scaler, 0.8, 1 / 60, 3, Duration.zero, changes);
    expect(changes, [closeTo(0.85, 1e-9)]);
    (scale, time) = run(scaler, scale, 1 / 30, 1.1, time, changes);
    expect(scale, closeTo(0.8, 1e-9));
    changes.clear();
    (scale, time) = run(scaler, scale, 1 / 60, 3.5, time, changes);
    expect(changes, isEmpty, reason: 'still waiting');
    (scale, time) = run(scaler, scale, 1 / 60, 1.5, time, changes);
    expect(changes, [closeTo(0.85, 1e-9)]);
  });

  test('a long pause between frames, such as a hidden window, is not a slow frame', () {
    final scaler = DynamicResolution();
    var (scale, time) = run(scaler, 1, 1 / 60, 1, Duration.zero);
    for (var k = 0; k < 20; k++) {
      time += const Duration(seconds: 1);
      scale = scaler.frame(time, scale, 0.5) ?? scale;
    }

    expect(scale, 1);
  });

  test('one slow frame now and then, a hitch, keeps the scale', () {
    final scaler = DynamicResolution();
    var scale = 1.0;
    var time = Duration.zero;
    for (var k = 0; k < 600; k++) {
      time += Duration(microseconds: k % 60 == 30 ? 40000 : 16667);
      scale = scaler.frame(time, scale, 0.5) ?? scale;
    }

    expect(scale, 1);
  });

  test('frames that often miss the refresh, as at 36 frames a second on a 60 Hz screen, step the scale down', () {
    final scaler = DynamicResolution();
    var scale = 1.0;
    var time = Duration.zero;
    for (var k = 0; k < 120; k++) {
      time += Duration(microseconds: k % 3 == 2 ? 50000 : 16667);
      scale = scaler.frame(time, scale, 0.5) ?? scale;
    }

    expect(scale, lessThan(1));
  });
}
