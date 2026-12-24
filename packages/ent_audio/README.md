# ent_audio

The audio backend of Ent Engine: it plays the engine's `AudioListener`, `Sound`, `PositionalSound` and
`AudioAnalyser` on the device's sound output. It is a Web Audio graph in C (buffer sources, gains with parameter
automation, equal-power panners with distance and cone gains, analysers) on [miniaudio], which plays the device and
decodes sound files. The C is compiled into the app by the package's build hook; there is nothing to install.

The graph follows Chrome's Web Audio implementation, and its tests compare it with Chrome: the same graphs rendered by
Chrome's `OfflineAudioContext` and by this package are equal sample for sample, but for HRTF panning, whose FFTs
round differently (120 dB and more below the signal). `PositionalSound` pans by HRTF, from Chromium's measured head
responses, so a sound can be heard in front, behind, above or below; it is clearest on headphones.

## Use

Install it once, before the first `AudioListener`:

```dart
import 'package:ent_audio/ent_audio.dart';
import 'package:ent_flutter/ent_flutter.dart';

void main() {
  NativeAudioContext.install();

  final listener = AudioListener();
  camera.add(listener);

  final sound = PositionalSound(listener);
  mesh.add(sound);

  AudioLoader().load('sounds/hit.wav', (buffer) {
    sound
      ..setBuffer(buffer as AudioBuffer)
      ..setRefDistance(20)
      ..play();
  });
}
```

`NativeAudioContext()` opens the default output device in stereo at its own rate and plays until `close()`.
`NativeAudioContext.offline()` renders on demand with `render()`, for tests. `createBuffer()` and
`decodeAudioData()` give Web Audio `AudioBuffer`s; `AudioLoader` decodes WAV, FLAC and MP3 through the context, at
its rate. The context's `create…()` calls return `ent`'s Web Audio interfaces (`GainNode`, `PannerNode`, …).

`createStreamSource(bytes)` streams a long file instead, such as music, decoding it as it plays: a sound plays it
through `setNodeSource`, and the source's own `start`, `stop`, `loop` and `onended` control it.

## Platforms

macOS, iOS and Android, as the renderers. Verified on macOS (an M1's output device). On iOS it runs in a game on an
iPhone 11, which has not yet been listened to; Android builds compile, not yet run on a device.

## Limits

- OGG Vorbis files are not decoded; MP3 files decode, but not exactly as Chrome's decoder does.

## License

MIT, © 2026 KAMORA Ltd.; see `LICENSE`.

It compiles miniaudio, and its graph follows Chromium's Web Audio code; their notices are in `THIRD_PARTY_NOTICES.md`.

[miniaudio]: https://github.com/mackron/miniaudio
