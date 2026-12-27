// Plays on this machine's default output device: an isolate that plays sounds and exits while they are still ending
// must not take the process down with it. On a machine without an output device the test is skipped.

import 'dart:isolate';

import 'package:ent_audio/ent_audio.dart';
import 'package:test/test.dart';

/// Opens a playing context, starts [count] short sounds ending one after another over the next half second, and
/// leaves its isolate at once, without closing the context: the sounds end after the isolate is gone.
void play(int count) {
  final context = NativeAudioContext();
  final buffer = context.createBuffer(1, context.sampleRate ~/ 100, context.sampleRate);

  for (var k = 0; k < count; k++) {
    context.createBufferSource()
      ..buffer = buffer
      ..connect(context.destination)
      ..start(context.currentTime + 0.05 + k * 0.5 / count);
  }

  Isolate.exit();
}

void main() {
  Object? missing;

  try {
    NativeAudioContext().close();
  } on StateError catch (e) {
    missing = e;
  }

  test('sounds that end after their isolate has exited leave the process running', () async {
    for (var k = 0; k < 5; k++) {
      final exit = ReceivePort();
      await Isolate.spawn(play, 200, onExit: exit.sendPort);
      await exit.first;
    }

    // Long enough for every sound started above to have ended on the device.
    await Future<void>.delayed(const Duration(seconds: 1));
  }, skip: missing == null ? false : 'no output device: $missing');
}
