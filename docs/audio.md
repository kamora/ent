# Audio

`ent` has audio classes ported from the reference (`AudioListener`, `Sound`, `PositionalSound`, `AudioAnalyser`) over a
Web Audio surface (`lib/src/audio/audio_context.dart`) that a platform package implements and installs as
`AudioContext.platform`. This page compares the ways to implement it and records the choice: `ent_audio`, our own
package on miniaudio (Kai, 2026-11-28).

## What a backend must do

From `audio_context.dart` and the classes that use it:

- Decode sound files into buffers (`AudioLoader`), and play a buffer from a source node: start with a delay and an
  offset, stop, loop between two points, playback rate and detune, an `onended` callback.
- Gain nodes, with parameters that ramp (`setTargetAtTime`, `linearRampToValueAtTime`) on an audio clock
  (`currentTime`).
- A panner node per positional sound, with the Web Audio panner model: position and orientation, distance model
  (linear, inverse, exponential) with reference distance, maximum distance and rolloff, and a directional cone (inner
  angle, outer angle, outer gain).
- One listener: position, forward and up.
- An analyser: `frequencyBinCount` and `getByteFrequencyData`.

## Candidates

Facts from pub.dev's API and the projects' own repositories and source, checked 2026-11-28. Nothing below was built or
run.

| | Package | Maintainer | License | 3D | Fit |
|---|---|---|---|---|---|
| flutter_soloud | 5.4.0, 2026-11-26; 619 likes, 210k downloads in 30 days | Marco Bavagnoli (alnitak; 1,998 of 2,317 commits), publisher marcobavagnoli.com | MIT, SoLoud under zlib; VST3 hosting is opt-in and off by default | Positional, Doppler, the three distance models (clamped at the maximum distance); **no cones**: `soloud_core_3d.cpp` reads `// (todo) vol *= conev;` | Everything else is there: decoding (MP3, WAV, FLAC, OGG), loops, speed, faders, filters, buses, FFT data. Android, iOS, macOS, Windows, Linux, web |
| miniaudio, our own package | A single C file (`miniaudio.h`, 4 MB), not on pub.dev | David Reid (mackron; 7.7k stars, active this week) | Public domain or MIT-0, the reader's choice | Positional, Doppler, the three distance models with Web Audio's formulas (also clamped at the maximum distance), **cones** (`ma_sound_set_cone`), listener with world up | Decoding (WAV, FLAC, MP3 built in), loops, pitch, fades, seeking, a node graph. No FFT: the analyser would be ours, in Dart |
| just_audio, audioplayers | 0.10.6 and 6.8.1; the most used players | ryanheise.com; Blue Fire | Apache-2.0/MIT; MIT | None | Players only; positional sound would have to be built on top. Ruled out |
| Smaller packages (minisound, flutter_al, flutter3d_audio, just_audio_engine, ...) | 0 to 15 likes, under 1,000 downloads in 30 days | Not examined | MIT, MPL-2.0, BSD-3-Clause | Not examined | Too few users to depend on |

Both real options clamp distance at the maximum distance for every model, where Web Audio clamps it only for the
linear one: past `maxDistance`, an inverse or exponential sound stops getting quieter. That would be a recorded
compatibility exception (or a large maximum distance by default).

## The two ways

1. **On flutter_soloud.** The backend is an adapter: Web Audio's nodes mapped onto SoLoud's voices, buses and 3D
   parameters. Fastest to a sound playing, on every platform at once. Costs: a large native dependency maintained
   mostly by one person, and cones missing.
2. **Our own package on miniaudio**, the way `wrangle` carries ANGLE: the C file compiled by a build hook on each
   platform, our FFI bindings, our analyser. Its model matches the Web Audio panner more closely, cones included, and
   we own the stack, the source being ours to keep. Costs: more work (bindings, a build hook for four platforms,
   decoding of OGG through another single file, stb_vorbis, the analyser).

## Decision

Kai chose the second way on 2026-11-28: closer to Web Audio, cones included, and the source is ours, as ANGLE is in
`wrangle`. miniaudio 0.11.26 is vendored in `packages/ent_audio/third_party/miniaudio/` and compiled by the package's
build hook (Objective-C with the audio frameworks linked on Apple platforms).

miniaudio plays the device and decodes. The graph is ent_audio's own, in C (`src/ent_audio.c`): its Web Audio nodes
(buffer source, gain with parameter automation, panner, analyser) follow the Web Audio specification and Chrome's
behaviour rather than miniaudio's node graph and spatializer. The graph renders in Web Audio's quanta of 128 frames
and mixes channels by Web Audio's rules, which miniaudio's graph does not. So distance and cone gain can match Web
Audio exactly, and a graph rendered offline can be compared sample by sample with the same graph rendered by
Chrome's `OfflineAudioContext`.

## Steps

1. The package, the build hook, decoding into buffers (done: WAV checked sample for sample).
2. The buffer source: start with delay, offset and duration, stop, loop points, playback rate, detune, `onended`
   (done: 24 scenarios in `fixtures/audio/sources.json` equal Chrome 158's rendering sample for sample).
3. Gain and parameter automation (`value`, `setTargetAtTime`, `linearRampToValueAtTime`) on the audio clock (done: 23
   scenarios in `fixtures/audio/params.json`, including changes made while rendering, equal Chrome's rendering and
   its parameter values).
4. The panner and the listener: equal-power panning, the three distance models, the cone (done: 33 scenarios in
   `fixtures/audio/panner.json`, moving sources and listeners included, equal Chrome's rendering; ent's own
   `AudioListener`, `Sound` and `PositionalSound` play on it).
5. The analyser: captured samples, the specification's windowed FFT and smoothing (done: 12 scenarios in
   `fixtures/audio/analyser.json`, FFT sizes from 32 to 32768; `getByteFrequencyData` equals Chrome's byte for byte;
   ent's `AudioAnalyser` finds a tone in its bin).
6. Device output in a Flutter app on macOS, iOS and Android, and sound in the voxels demo (in progress: plays on the
   Mac's output device, in tests and inside the sandboxed voxels app; iOS and Android apps build; not yet heard).

Each of steps 2 to 5 is checked against Chrome's offline rendering of the same graph.

## What matching Chrome takes

- The graph renders in quanta of 128 frames; playback rate and detune are read once per quantum.
- Every started source renders, connected or not: Chrome ends an unconnected source on time and fires its `onended`.
- Parameter values are 32-bit floats, and Chrome computes `detune / 1200` in that precision.
- A start between two frames begins at the next frame with the playhead moved on by the difference; reading between
  frames interpolates linearly, and past the last frame extrapolates from the last two.
- The C is compiled with `-ffp-contract=off`: a fused multiply-add rounds the interpolation differently by one bit.
- Parameter automation is a port of Chromium's timeline for the three kinds of event ent uses: setting the value
  schedules it at the current time, a ramp with nothing before it starts from the value it was scheduled at, an
  approach to a target steps by a discrete time constant and snaps once it converges, and a parameter read once per
  quantum (playback rate, detune) uses the quantum rate for that constant. Exponential ramps, value curves and
  cancelling are not ported: ent's audio classes do not use them.
- The panner is a port of Chromium's PannerHandler with its equal-power panner. Positions, directions and the angles
  between them are 32-bit floats, as in Chromium's vector math: computing the azimuth in double changes the output.
  A panner computes a direction and gain per frame whenever its own or the listener's position or direction changes
  within the quantum, as ent's audio classes make them do with a ramp every frame.
- As in Chrome, only the linear distance model stops at `maxDistance`; the inverse and exponential ones keep falling,
  so the clamping noted under the candidates above does not apply to ent_audio.
- The analyser follows Chromium's RealtimeAnalyser: the input mixed down to one channel in a ring, a Blackman window,
  the FFT, magnitudes scaled by the size and kept as 32-bit floats, then smoothed. An analyser renders every quantum
  even with nothing connected to its output, as ent's `AudioAnalyser` leaves it. The FFT is ent_audio's own, so its
  rounding differs from Chrome's: `getFloatFrequencyData` agrees within 0.001 dB above -100 dB and differs by up to a
  few decibels far below, from -128 dB down, while the bytes, which stop at -100 dB, are identical.

## Playing

`NativeAudioContext.install()` makes ent's audio classes play through ent_audio: the first `AudioListener` opens
the default output device in stereo, at the device's own rate, as a Web Audio `AudioContext` does. The device asks
for frames in its own amounts; the graph renders a quantum at a time and keeps what the device has not taken yet.
A playing context stays alive until `close()`, which stops the device before anything is freed.
`NativeAudioContext.offline()` renders on demand instead, for tests.

On Apple platforms the hook compiles miniaudio as Objective-C through `src/apple.m` (clang takes the language from
the file's extension) and links Foundation, Core Audio and Audio Toolbox (and AVFoundation on iOS, where miniaudio's
default audio session is Ambient: it follows the silent switch and mixes with other apps).

## HRTF

Kai chose to port Chromium's HRTF panning on 2026-11-29. HRTF, the head-related transfer function, is how the head,
the outer ears and the body change a sound on its way into each ear, depending on where it comes from; besides the
difference in loudness that equal-power panning gives, it carries the difference in arrival time and the filtering
that lets a listener tell front from back and up from down. It works best on headphones.

- **The data.** Chromium's `third_party/blink/renderer/platform/audio/resources/Composite.flac` (vendored in
  `packages/ent_audio/third_party/hrtf/`, embedded by `tool/composite.dart` as `src/composite.h`): 240 stereo
  responses of 256 frames at 44.1 kHz, 24 azimuths 15 degrees apart at 10 elevations, IRCAM LISTEN subject C.
  Its terms, as found on 2026-11-29: no primary grant was found. WebKit and Chromium ship it in their BSD trees
  without a separate license; Firefox's copy (`dom/media/webaudio/blink/IRC_Composite_C_R0195-incl.cpp`) says the
  data "was derived for Webkit by Chris Rogers through averaging of impulse responses from the IRCAM Listen HRTF
  Database" and "has been granted to the Public Domain". WebKit bug 98294, which the resource README cites, is about
  the file's order only.
- **The database** (done, a940c8e): at a context's rate each response is resampled as Chromium does
  (`media::SincResampler`, its NEON sums), its average group delay is taken out and kept as the ear's delay, and it
  becomes the FFT of a 512-frame convolver; 7 azimuths are blended between each measured pair in the frequency
  domain. 3,840 kernels, about 8 MB, built in about 0.2 s.
- **Building it** (2026-11-30, after the voxels demo stalled for 0.2 s on its first rocket): as Chromium's
  `HRTFDatabaseLoader`, the first panner set to HRTF at a rate starts building that rate's database on a thread of its
  own, and the database is kept for the life of the process. Until it is ready, a panner on a playing context passes
  its input through unpanned, still scaled by distance and cone, as Chromium's `HRTFPanner` does with no database; an
  offline context waits for it before rendering (Chromium's `WaitForHRTFDatabaseLoaderThreadCompletion`), so its
  output is panned throughout. Choosing HRTF no longer waits for the build (the test allows it 50 ms)
  (`test/hrtf_loading_test.dart`). Unlike Chromium, which frees a database when its last panner goes, ours stays.
- **The panner** (done, uncommitted): per ear a delay line and two FFT convolvers, crossfading over 2048 frames
  when the direction changes, as Chromium's HRTFPanner. 30 scenarios in `fixtures/audio/hrtf.json` (48 kHz) and
  `hrtf_44100.json` agree with Chrome to 120 to 135 dB below the signal: the FFTs' rounding, which computing ours in
  32-bit floats moves by up to 10 dB either way. Two causes of larger differences were found on the way and fixed:
  - Chromium reads the file's 16-bit samples as media's `SignedInt16SampleTypeTraits` does, dividing negative ones
    by 32768 and positive ones by 32767; miniaudio divides both by 32768, which left about -90 dB.
  - A node whose inputs are silent for longer than its latency and tail stops processing in Chromium
    (`AudioHandler::ProcessIfNecessary`), so an HRTF panner's crossfade does not move on while nothing plays. Every
    node now follows that rule; sources flag silence as Chromium's do.
- **Cost**: 8 moving sources take 1.1 s of one M1 core per 10 s of audio (equal power: 0.23 s), about 1.4 % per
  source; the FFT is a plain radix-2 one, with room to spare.
- **Then** ent's `PositionalSound` uses it; its CPU cost per sound is measured; a release.

## Limits

- MP3 decodes through miniaudio's decoder, not Chrome's (FFmpeg's), so a decoded MP3 is not compared with Chrome's.
  WAV and 16-bit FLAC files decode as Chrome's do, sample for sample (`fixtures/audio/decode.json`).
- The device thread and Dart calls share one lock; a long Dart call could make the device miss a deadline. Dart's
  calls hold it only to change a few values.
- A change of the default output device (headphones plugged in) is left to miniaudio; not checked.
