// Decodes the files of fixtures/audio/decode.json at the context rate and compares them with Chrome's
// decodeAudioData of the same files (tool/reference/audio/render.mjs), sample for sample.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ent_audio/src/buffer.dart';
import 'package:test/test.dart';

final _root = '../../fixtures/audio';

void main() {
  final doc = jsonDecode(File('$_root/decode.json').readAsStringSync()) as Map<String, dynamic>;

  for (final MapEntry(:key, :value) in (doc['scenarios'] as Map<String, dynamic>).entries) {
    test(key, () {
      final file = (value as Map<String, dynamic>)['file'] as String?;
      final bytes = File(file == null ? '$_root/decode/$key.wav' : '../../$file').readAsBytesSync();
      final expected = File('$_root/decode/$key.f32').readAsBytesSync().buffer.asFloat32List();
      final buffer = NativeBuffer.decode(bytes, doc['rate'] as int);

      expect(buffer.sampleRate, doc['rate']);
      expect(buffer.numberOfChannels * buffer.length, expected.length);

      for (var c = 0; c < buffer.numberOfChannels; c++) {
        final channel = buffer.getChannelData(c);
        final reference = Float32List.sublistView(expected, c * buffer.length, (c + 1) * buffer.length);

        for (var i = 0; i < buffer.length; i++) {
          if (channel[i] != reference[i]) {
            fail('channel $c frame $i: ${channel[i]} vs ${reference[i]}');
          }
        }
      }
    });
  }
}
