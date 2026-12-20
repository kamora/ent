import 'package:ent_renderer/ent_renderer.dart' show Quality;
import 'package:ent_renderer/src/quality_round.dart';
import 'package:flutter_test/flutter_test.dart';

// Feeds [round] frames [ms] apart, after a first frame at 0, until it chooses; returns the choice and the levels the
// frames were drawn at.
(Quality, List<Quality>) run(QualityRound round, double Function(Quality level) ms) {
  final levels = <Quality>[];
  var time = Duration.zero;

  for (var i = 0; i < 100; i++) {
    levels.add(round.level);
    final chosen = round.frame(time);

    if (chosen != null) {
      return (chosen, levels);
    }

    time += Duration(microseconds: (ms(round.level) * 1000).round());
  }

  throw StateError('no choice after 100 frames');
}

void main() {
  test('fast frames go from medium to high and choose high', () {
    final (chosen, levels) = run(QualityRound(), (_) => 16);
    expect(chosen, Quality.high);

    // Each level: a first frame and two warm ones, then three of five decide, at the start of the frame after them,
    // which is the first at high.
    expect(levels, [...List.filled(6, Quality.medium), ...List.filled(5, Quality.high)]);
  });

  test('slow frames at medium choose low without trying high', () {
    final (chosen, levels) = run(QualityRound(), (_) => 96);
    expect(chosen, Quality.low);
    expect(levels, List.filled(6, Quality.medium));
  });

  test('medium that fits and high that does not choose medium', () {
    final (chosen, _) = run(QualityRound(), (level) => level == Quality.high ? 40 : 20);
    expect(chosen, Quality.medium);
  });

  test('a frame exactly at the budget fits; one microsecond over does not', () {
    expect(run(QualityRound(fps: 25), (_) => 40).$1, Quality.high);
    expect(run(QualityRound(fps: 25), (_) => 40.001).$1, Quality.low);
  });

  test('warm frames are not counted', () {
    final round = QualityRound();
    var time = Duration.zero;

    // Two slow frames that prepare shaders, then fast ones: medium fits.
    for (final ms in [0, 3000, 2000, 16, 16]) {
      time += Duration(milliseconds: ms);
      expect(round.frame(time), isNull);
    }

    expect(round.level, Quality.medium);
    time += const Duration(milliseconds: 16);
    expect(round.frame(time), isNull);
    expect(round.level, Quality.high);
  });

  test('the median decides: one slow frame among fast ones still fits', () {
    final round = QualityRound();
    var time = Duration.zero;

    for (final ms in [0, 500, 500, 200, 16, 16, 16]) {
      time += Duration(milliseconds: ms);
      round.frame(time);
    }

    expect(round.level, Quality.high);
  });

  test('a pause is not timed as a frame', () {
    final round = QualityRound();
    var time = Duration.zero;

    for (var i = 0; i < 4; i++) {
      round.frame(time);
      time += const Duration(milliseconds: 16);
    }

    round.pause();
    time += const Duration(seconds: 30);

    // After the pause the level starts over: a first frame and two warm ones, then fast frames fit.
    for (var i = 0; i < 6; i++) {
      round.frame(time);
      time += const Duration(milliseconds: 16);
    }

    expect(round.level, Quality.high);
  });
}
