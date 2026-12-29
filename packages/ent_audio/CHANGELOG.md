## 0.1.4

- Works with `ent` 0.2 as well as 0.1. Nothing else changes.

## 0.1.3

- Fixes a crash: the audio thread told Dart of each source that ended by calling a Dart callback, and once that
  callback was gone, as when the app quits or the isolate that played exits while sounds are still ending, the call
  took the process down. The audio thread now never calls into Dart: it marks the sources that end, and the context
  asks for them, a playing context every 15 ms while any source plays, an offline one after each render. A test exits
  isolates while their sounds are ending, and crashed before.

## 0.1.2

- Fixes a hang: the audio thread reported a source that had ended to Dart while holding the context's lock, and a
  report waits while Dart's garbage collector runs, whose finalizers take that lock to release dropped nodes; with many
  short sounds the two could wait for each other for ever, freezing the app. Ended sources are now reported once the
  lock is let go. A device test plays thousands of short sources while the collector frees nodes, and hung before.

## 0.1.1

- `NativeAudioContext.createStreamSource(data)`: a source that streams an encoded WAV, FLAC or MP3 file, decoding it
  a quantum at a time as it plays, at the context's rate, so music holds its file in memory rather than its decoded
  samples. It starts, stops, loops and ends as a buffer source does, has no buffer, and ignores the playback rate,
  detune and loop points. An Ent extension to Web Audio, whose media element source would do this.

## 0.1.0

- The first stable version, on `ent` 0.1.0. Within 0.1 its API only grows; a change that breaks it comes with 0.2.0.
- A test checks that nodes, sources and buffers Dart has dropped are freed, a playing source only once it has ended.
  The native library gains two internal counters for it (live buffers, and the nodes a context holds); the API is
  unchanged.

## 0.1.0-dev.4

- The build hook returns at once when Flutter runs it for a build that collects no code assets, such as
  `flutter run`'s asset pass, instead of throwing "HookConfig.code should only be accessed when building code
  assets": an app depending on ent_audio runs again under `flutter run`.

## 0.1.0-dev.3

- Needs `ent` 0.1.0-dev.7: plays `Sound` and `PositionalSound`. The package exports only `NativeAudioContext`, whose
  methods return `ent`'s Web Audio interfaces (`AudioBuffer`, `GainNode`, `PannerNode`, ...); buffers report
  `numberOfChannels`, and the media element and stream sources are gone.
- The HRTF database builds on a thread of its own, as Chromium's does: the first HRTF panner at a rate no longer
  stalls its caller (about 0.2 s). Until it is ready a playing context's panner passes its input through unpanned, as
  Chromium's does; an offline context waits for it, so its renders are unchanged.

## 0.1.0-dev.2

- HRTF panning, which `PositionalAudio` asks for: Chromium's measured head responses (IRCAM LISTEN, averaged for
  WebKit) as its HRTF panner uses them, so a sound is heard in front, behind, above or below. Within 120 dB of
  Chrome's rendering.
- Decoding follows Chrome's `decodeAudioData`: integer samples convert as Chrome converts them (positive 16-bit values
  divided by 32767, negative ones by 32768), and a change of rate uses Chrome's sinc resampler; WAV and 16-bit FLAC
  decode as Chrome's do, sample for sample.
- Nodes whose inputs have been silent past their latency and tail rest, as in Chrome.
- The build hook rebuilds when the C sources it includes change.

## 0.1.0-dev.1

- First release: `NativeAudioContext`, a Web Audio context on miniaudio that plays on the output device (or renders
  offline), and `NativeAudioContext.install()` for `ent`'s audio classes. Buffer sources, gains, parameter automation
  (`value`, `linearRampToValueAtTime`, `setTargetAtTime`), equal-power panners with the three distance models and
  cones, the listener and analysers, equal to Chrome's rendering; WAV, FLAC and MP3 decoding.
