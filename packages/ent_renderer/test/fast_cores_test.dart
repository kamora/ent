import 'package:ent_renderer/src/fast_cores.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the cores of the highest max clock are chosen', () {
    // A Galaxy A22: six 1.8 GHz cores and two at 2.0 GHz.
    expect(fastestCores({for (var c = 0; c < 6; c++) c: 1800000, 6: 2000000, 7: 2000000}), [6, 7]);
  });

  test('one core alone at the top is joined by the next clock', () {
    expect(fastestCores({0: 1800000, 1: 1800000, 2: 2400000, 3: 2400000, 4: 2400000, 5: 3000000}), [2, 3, 4, 5]);
  });

  test('cores all alike, or no clocks, choose nothing', () {
    expect(fastestCores({0: 2000000, 1: 2000000, 2: 2000000}), isEmpty);
    expect(fastestCores({}), isEmpty);
  });

  test('off Android, holding and releasing change nothing and do not throw', () {
    FastCores.hold();
    FastCores.hold();
    FastCores.release();
    FastCores.release();
  });
}
