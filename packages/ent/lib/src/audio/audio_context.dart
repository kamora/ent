part of '../../ent.dart';

// The Web Audio API surface the engine uses, as interfaces a platform package implements (E-PLATFORM), under Web
// Audio's own names; only its listener is `AudioContextListener`, since `AudioListener` is the scene's listener object.
// An optional member the reference tests for (`listener.positionX`, `source.detune`) is nullable here.

/// A Web Audio `AudioNode`.
abstract class AudioNode {
  /// `node.connect( destination )`.
  void connect(AudioNode destination);

  /// `node.disconnect( destination )`; without [destination], all outgoing connections.
  void disconnect([AudioNode? destination]);
}

/// A Web Audio `AudioParam`.
abstract class AudioParam {
  /// The current value.
  double get value;

  set value(double value);

  /// Starts an exponential approach to [target] at [startTime] with [timeConstant].
  void setTargetAtTime(double target, double startTime, double timeConstant);

  /// Schedules a linear ramp to [value], reached at [endTime].
  void linearRampToValueAtTime(double value, double endTime);
}

/// A Web Audio `GainNode`.
abstract class GainNode implements AudioNode {
  /// The amount of gain to apply.
  AudioParam get gain;
}

/// A Web Audio `AudioBuffer`: decoded or created audio, one plane of float samples per channel.
abstract class AudioBuffer {
  /// The number of channels.
  int get numberOfChannels;

  /// The frames per second.
  int get sampleRate;

  /// The number of frames.
  int get length;

  /// The duration of the PCM audio data in seconds.
  double get duration;

  /// The samples of [channel], from -1 to 1: a view of the buffer, so writing to it changes the buffer.
  Float32List getChannelData(int channel);
}

/// A Web Audio `AudioBufferSourceNode`.
abstract class AudioBufferSourceNode implements AudioNode {
  /// The audio played.
  AudioBuffer? buffer;

  /// Whether playback repeats between [loopStart] and [loopEnd].
  bool loop = false;

  /// Where a loop starts, in seconds.
  double loopStart = 0;

  /// Where a loop ends, in seconds; 0 loops the whole buffer.
  double loopEnd = 0;

  /// Called when playback ends (`source.onended`).
  void Function()? onended;

  /// The detune parameter, or `null` where the platform lacks it (the reference tests `source.detune !== undefined`).
  AudioParam? get detune;

  /// The playback rate parameter.
  AudioParam get playbackRate;

  /// `source.start( when, offset, duration )`; a `null` [duration] (`undefined` in the reference) plays to the end.
  void start([double when = 0, double offset = 0, double? duration]);

  /// `source.stop( when )`; the reference's `pause()` calls it with no argument (`null`), which Web Audio reads as `0`.
  void stop([double? when]);
}

/// A Web Audio `PannerNode`.
abstract class PannerNode implements AudioNode {
  /// The spatialization algorithm: `'equalpower'` or `'HRTF'`.
  String panningModel = 'equalpower';

  /// How volume falls with distance: `'linear'`, `'inverse'` or `'exponential'`.
  String distanceModel = 'inverse';

  /// The distance at which volume starts to fall.
  double refDistance = 1;

  /// The distance past which volume falls no further.
  double maxDistance = 10000;

  /// How quickly volume falls with distance.
  double rolloffFactor = 1;

  /// The angle, in degrees, of the cone inside which the volume is full.
  double coneInnerAngle = 360;

  /// The angle, in degrees, of the cone outside which the volume is [coneOuterGain].
  double coneOuterAngle = 360;

  /// The volume outside [coneOuterAngle].
  double coneOuterGain = 0;

  /// The position and orientation parameters, or `null` where the platform only has the deprecated
  /// [setPosition]/[setOrientation] (the reference tests `panner.positionX`).
  AudioParam? get positionX;

  /// The y position; see [positionX].
  AudioParam? get positionY;

  /// The z position; see [positionX].
  AudioParam? get positionZ;

  /// The x of the direction the source faces; see [positionX].
  AudioParam? get orientationX;

  /// The y of the direction the source faces; see [positionX].
  AudioParam? get orientationY;

  /// The z of the direction the source faces; see [positionX].
  AudioParam? get orientationZ;

  /// The deprecated `panner.setPosition( x, y, z )`.
  void setPosition(double x, double y, double z);

  /// The deprecated `panner.setOrientation( x, y, z )`.
  void setOrientation(double x, double y, double z);
}

/// A Web Audio `AnalyserNode`.
abstract class AnalyserNode implements AudioNode {
  /// The window size of the FFT.
  int fftSize = 2048;

  /// Half of [fftSize]: the number of data values for the visualization.
  int get frequencyBinCount;

  /// How much of the previous analysis each new one keeps, from 0 to 1.
  double smoothingTimeConstant = 0.8;

  /// The decibels that [getByteFrequencyData] maps to 0.
  double minDecibels = -100;

  /// The decibels that [getByteFrequencyData] maps to 255.
  double maxDecibels = -30;

  /// Copies the current frequency data into [array].
  void getByteFrequencyData(Uint8List array);

  /// Copies the magnitude of each frequency in decibels into [array].
  void getFloatFrequencyData(Float32List array);
}

/// A Web Audio `AudioListener`: the position and orientation of the listener in the audio scene.
abstract class AudioContextListener {
  /// The position, forward and up parameters, or `null` where the platform only has the deprecated
  /// [setPosition]/[setOrientation] (the reference tests `listener.positionX`).
  AudioParam? get positionX;

  /// The y position; see [positionX].
  AudioParam? get positionY;

  /// The z position; see [positionX].
  AudioParam? get positionZ;

  /// The x of the direction the listener faces; see [positionX].
  AudioParam? get forwardX;

  /// The y of the direction the listener faces; see [positionX].
  AudioParam? get forwardY;

  /// The z of the direction the listener faces; see [positionX].
  AudioParam? get forwardZ;

  /// The x of the listener's up direction; see [positionX].
  AudioParam? get upX;

  /// The y of the listener's up direction; see [positionX].
  AudioParam? get upY;

  /// The z of the listener's up direction; see [positionX].
  AudioParam? get upZ;

  /// The deprecated `listener.setPosition( x, y, z )`.
  void setPosition(double x, double y, double z);

  /// The deprecated `listener.setOrientation( x, y, z, xUp, yUp, zUp )`.
  void setOrientation(double x, double y, double z, double xUp, double yUp, double zUp);
}

/// A Web Audio `AudioContext` (in the reference: `window.AudioContext`). Its static members manage the engine's one
/// global context, which [AudioListener] and the sounds play through.
abstract class AudioContext {
  /// Creates the platform audio context on first use (in the reference:
  /// `new ( window.AudioContext || window.webkitAudioContext )()`); `null` until a platform package installs it
  /// (E-PLATFORM).
  static AudioContext Function()? platform;

  static AudioContext? _shared;

  /// Returns the global audio context, creating it on first use. Without a context set by [setContext] and without a
  /// [platform], this throws a [StateError] (the reference throws a `TypeError` where `window.AudioContext` does not
  /// exist).
  static AudioContext getContext() {
    if (_shared == null) {
      final create = platform;

      if (create == null) {
        throw StateError('ENT.AudioContext: getContext() needs a platform (AudioContext.platform).');
      }

      _shared = create();
    }

    return _shared!;
  }

  /// Allows to set the global audio context from outside; `null` makes [getContext] create a new one (`undefined` in
  /// the reference).
  static void setContext(AudioContext? value) {
    _shared = value;
  }

  /// The final destination of all audio in the context.
  AudioNode get destination;

  /// The time in seconds of the context's audio clock.
  double get currentTime;

  /// The listener used for 3D spatialization.
  AudioContextListener get listener;

  /// A new gain node.
  GainNode createGain();

  /// A new node that plays an [AudioBuffer].
  AudioBufferSourceNode createBufferSource();

  /// A new panner node, for positional audio.
  PannerNode createPanner();

  /// A new analyser node, for frequency data.
  AnalyserNode createAnalyser();

  /// `context.createMediaElementSource( mediaElement )` for a platform media element.
  AudioNode createMediaElementSource(Object mediaElement);

  /// `context.createMediaStreamSource( mediaStream )` for a platform media stream.
  AudioNode createMediaStreamSource(Object mediaStream);
}
