// The HRTF database built from the measured responses: its size and the delays between the ears, which follow from
// where the ears are.

import 'dart:ffi';

import 'package:ent_audio/src/bindings.dart' as native;
import 'package:ffi/ffi.dart';
import 'package:test/test.dart';

void main() {
  for (final rate in [44100, 48000]) {
    group('at $rate Hz', () {
      late Pointer<native.Hrtf> hrtf;
      final out = malloc<Float>(1024);

      setUpAll(() {
        final watch = Stopwatch()..start();
        hrtf = native.hrtfCreate(rate);
        print('built in ${watch.elapsedMilliseconds} ms');
      });

      tearDownAll(() {
        native.hrtfFree(hrtf);
        malloc.free(out);
      });

      // Elevation 3 is 0 degrees; azimuth index 48 is 90 degrees.
      double delay(int azimuth, int ear) => native.hrtfRead(hrtf, 3, azimuth, ear, out);

      test('kernels are FFTs of 512 frames', () {
        expect(native.hrtfFftSize(hrtf), 512);
      });

      test('a source in front reaches both ears together', () {
        expect((delay(0, 0) - delay(0, 1)).abs(), lessThan(1));
      });

      test('a source at the side reaches the far ear about 0.6 ms later', () {
        final difference = (delay(48, 0) - delay(48, 1)).abs() / rate;

        expect(difference, inInclusiveRange(0.0004, 0.0009));
      });

      test('mirrored sides swap the ears', () {
        expect(delay(48, 0), closeTo(delay(144, 1), 2));
        expect(delay(48, 1), closeTo(delay(144, 0), 2));
      });

      test('every kernel is finite', () {
        for (var e = 0; e < 10; e++) {
          for (var a = 0; a < 192; a++) {
            for (var ear = 0; ear < 2; ear++) {
              final d = native.hrtfRead(hrtf, e, a, ear, out);

              expect(d.isFinite, isTrue);
              expect(out.asTypedList(512).every((v) => v.isFinite), isTrue, reason: 'elevation $e azimuth $a ear $ear');
            }
          }
        }
      });
    });
  }
}
