// The reference unit tests of PositionalAudio (here PositionalSound), plus Dart tests of the source behaviour (the
// matrix-world code paths are checked against the reference in sound_test.dart's scenario).

import 'package:test/test.dart';
import 'package:ent/ent.dart';

import 'fake_web_audio.dart';

void main() {
  group('Audios', () {
    group('PositionalSound', () {
      setUp(() {
        resetAudioLog();
        AudioContext.setContext(FakeContext());
      });

      tearDown(() {
        AudioContext.setContext(null);
        setConsoleFunction(null);
      });

      // INHERITANCE
      test('Extending', () {
        final listener = AudioListener();
        final Object object = PositionalSound(listener);
        expect(object is Sound, true, reason: 'PositionalSound extends from Sound');
      });

      // INSTANCING
      test('Instancing', () {
        final listener = AudioListener();
        final object = PositionalSound(listener);
        expect(object, isNotNull, reason: 'Can instantiate a PositionalSound.');
      });

      // Dart tests of the source behaviour

      test('panner getOutput connect disconnect', () {
        final object = PositionalSound(AudioListener());
        expect(object.panner.panningModel, 'HRTF');
        expect(object.getOutput(), same(object.panner));
        object.setNodeSource(FakeNode('osc'));
        object.disconnect();
        expect(audioLog, [
          'connect gain1 destination',
          'connect gain2 gain1',
          'connect panner1 gain2',
          'connect osc panner1',
          'connect panner1 gain2',
          'disconnect osc panner1',
          'disconnect panner1 gain2',
        ]);
      });

      test('getRefDistance setRefDistance getRolloffFactor setRolloffFactor getDistanceModel setDistanceModel '
          'getMaxDistance setMaxDistance setDirectionalCone', () {
        final object = PositionalSound(AudioListener())
          ..setRefDistance(20)
          ..setRolloffFactor(2)
          ..setDistanceModel('exponential')
          ..setMaxDistance(50)
          ..setDirectionalCone(30, 60, 0.1);
        expect(
          [object.getRefDistance(), object.getRolloffFactor(), object.getDistanceModel(), object.getMaxDistance()],
          [20, 2, 'exponential', 50],
        );
        expect(
          [object.panner.coneInnerAngle, object.panner.coneOuterAngle, object.panner.coneOuterGain],
          [30, 60, 0.1],
        );
      });

      test('updateMatrixWorld skips a stopped buffer source', () {
        final object = PositionalSound(AudioListener())..setBuffer(FakeBuffer(1));
        final before = audioLog.length;
        object.updateMatrixWorld();
        expect(audioLog.length, before);
      });

      test('clone', () {
        final object = PositionalSound(AudioListener())..setBuffer(FakeBuffer(1));
        final clone = object.clone();
        expect(clone, isA<PositionalSound>());
        expect(clone.buffer, same(object.buffer));
      });
    });
  });
}
