import 'package:ent_renderer/src/shadows.dart';
import 'package:flutter_test/flutter_test.dart';

// How ShadowAtlas.pack places the shadow maps of a frame: rows of maps, the tallest first, in an atlas as wide as the
// widest map while the rows fit.

// Expects [sizes] packed into an atlas [width] × [height] with the first texels [origins].
void expectPacked(List<(int, int)> sizes, int width, int height, List<(int, int)?> origins) {
  final (w, h, o) = ShadowAtlas.pack(sizes);
  expect((w, h), (width, height));
  expect(o, origins);
}

void main() {
  test('one map fills the atlas', () {
    expectPacked([(2048, 2048)], 2048, 2048, [(0, 0)]);
  });

  test('a narrower map starts a row of its own below a wider one', () {
    expectPacked([(128, 192), (512, 512)], 512, 704, [(0, 512), (0, 0)]);
  });

  test('maps share a row while it is wide enough, the tallest first', () {
    expectPacked([(256, 128), (256, 256), (512, 512)], 512, 768, [(256, 512), (0, 512), (0, 0)]);
  });

  test("a point light's strip of six faces is one map", () {
    expectPacked([(512, 512), (6 * 256, 256)], 1536, 768, [(0, 0), (0, 512)]);
  });

  test('the atlas grows wider when the rows would pass the largest size', () {
    expectPacked([(4096, 4096), (4096, 4096), (4096, 4096)], 8192, 8192, [(0, 0), (4096, 0), (0, 4096)]);
  });

  test('maps that cannot fit get no place', () {
    expectPacked([(8192, 8192), (16, 16)], 8192, 8192, [(0, 0), null]);
    expectPacked([(16384, 16)], 8192, 1, [null]);
  });
}
