import 'dart:async' as async;
import 'dart:ffi';
import 'dart:typed_data';

import 'package:ent/ent.dart';
import 'package:ffi/ffi.dart';

import 'bindings.dart' as native;
import 'buffer.dart';

/// A Web Audio context on ent_audio's native graph.
///
/// [NativeAudioContext.new] plays on the default output device; [NativeAudioContext.offline] renders on demand with
/// [render] instead.
final class NativeAudioContext implements AudioContext, AudioDecodingContext, Finalizable {
  /// A context playing in stereo on the default output device, at the device's rate, until [close]. Throws a
  /// [StateError] when there is no device to play on.
  ///
  /// A playing context stays alive until [close], whether or not it is still referenced.
  NativeAudioContext() : this._(native.contextOpen, playing: true);

  /// A context that renders [channels] channels at [sampleRate] frames per second only when [render] asks.
  NativeAudioContext.offline({int sampleRate = 48000, int channels = 2})
    : this._(() => native.contextCreate(sampleRate, channels), playing: false);

  NativeAudioContext._(Pointer<native.Context> Function() open, {required this.playing}) {
    pointer = open();

    if (pointer == nullptr) {
      throw StateError('ENT.NativeAudioContext: ${playing ? 'no output device to play on' : 'out of memory'}.');
    }

    if (playing) {
      _open.add(this);
    } else {
      _finalizer.attach(this, pointer.cast(), detach: this);
    }

    sampleRate = native.contextRate(pointer);
    channels = native.contextChannels(pointer);
    destination = NativeNode._(this, native.contextDestination(pointer), held: false);
    listener = NativeListener._(NativeNode._(this, native.contextListener(pointer), held: false));
  }

  /// Makes ent's audio classes play through ent_audio: the first [AudioListener] creates a playing
  /// [NativeAudioContext] as the engine's [AudioContext].
  static void install() {
    AudioContext.platform = NativeAudioContext.new;
  }

  static final _finalizer = NativeFinalizer(native.contextRelease);

  /// The playing contexts, held until they are closed: their device calls back into them.
  static final _open = <NativeAudioContext>{};

  /// Whether the context plays on a device.
  final bool playing;

  /// The frames per second.
  late final int sampleRate;

  /// The number of output channels.
  late final int channels;

  /// The native context.
  late final Pointer<native.Context> pointer;

  /// The sources started and not ended yet, by id: held here so that they play to their end.
  final Map<int, NativeBufferSource> _playing = {};

  /// How often a playing context asks the native side which of its sources have ended, while any plays: the device's
  /// thread never calls into Dart, which may be gone by then, as when the isolate that played has exited.
  static const asking = Duration(milliseconds: 15);

  /// Asks every [asking] while a playing context's sources play.
  async.Timer? _asking;

  bool _closed = false;

  @override
  late final AudioNode destination;

  @override
  double get currentTime => native.contextTime(pointer);

  @override
  late final AudioContextListener listener;

  /// A silent buffer, as Web Audio's `createBuffer`.
  AudioBuffer createBuffer(int channels, int length, int sampleRate) {
    return NativeBuffer(channels, length, sampleRate);
  }

  @override
  AudioBufferSourceNode createBufferSource() {
    return NativeBufferSource._(this);
  }

  /// A source that streams an encoded WAV, FLAC or MP3 file, [data], decoding it a little at a time as it plays, at
  /// the context's rate: for music, which decoded whole would take far more memory than the file. It plays as a
  /// buffer source does (`start`, `stop`, `loop`, `onended`), from its start or the start's offset and looping whole;
  /// it has no buffer, and ignores `playbackRate`, `detune` and the loop points. An Ent extension to Web Audio, whose
  /// media element source would do this.
  AudioBufferSourceNode createStreamSource(Uint8List data) {
    final source = NativeBufferSource._(this);
    final code = using((arena) {
      final copy = arena<Uint8>(data.length);
      copy.asTypedList(data.length).setAll(0, data);
      return native.sourceStream(source.pointer, copy, data.length);
    });

    if (code != 0) {
      throw FormatException('ENT.NativeAudioContext: the stream could not be decoded (miniaudio error $code).');
    }

    source._streaming = true;
    return source;
  }

  @override
  GainNode createGain() {
    return NativeGain._(this);
  }

  @override
  PannerNode createPanner() {
    return NativePanner._(this);
  }

  @override
  AnalyserNode createAnalyser() {
    return NativeAnalyser._(this);
  }

  /// Decodes WAV, FLAC or MP3 [data] at the context's rate.
  @override
  Future<AudioBuffer> decodeAudioData(ByteBuffer data) async {
    return NativeBuffer.decode(data.asUint8List(), sampleRate);
  }

  /// Renders the next [frames] frames, rounded up to whole quanta of 128, and returns each channel's first [frames].
  /// Sources that end meanwhile call their `onended` once the caller yields to the event loop.
  List<Float32List> render(int frames) {
    if (playing) {
      throw StateError('ENT.NativeAudioContext: a playing context renders on its device.');
    }

    final quanta = (frames + 127) ~/ 128;

    return using((arena) {
      final out = arena<Float>(quanta * 128 * channels);
      native.contextRender(pointer, out, quanta);
      async.Timer.run(_collect);

      final all = out.asTypedList(quanta * 128 * channels);
      return [for (var c = 0; c < channels; c++) all.sublist(c * quanta * 128, c * quanta * 128 + frames)];
    });
  }

  /// Stops the device, if the context plays on one, and releases the native context; the context cannot be used
  /// afterwards.
  void close() {
    if (_closed) {
      return;
    }

    _closed = true;
    _asking?.cancel();
    _asking = null;
    _open.remove(this);
    _finalizer.detach(this);
    native.contextRelease.asFunction<void Function(Pointer<Void>)>()(pointer.cast());
    _playing.clear();
  }

  // A source has started: a playing context asks, from now until its last source has ended, which have ended.
  void _started(int id, NativeBufferSource source) {
    _playing[id] = source;

    if (playing) {
      _asking ??= async.Timer.periodic(asking, (_) => _collect());
    }
  }

  // Asks the native side which sources have ended since last time, and tells each of them, by its `onended`.
  void _collect() {
    if (_closed) {
      return;
    }

    final ended = using((arena) {
      final ids = arena<Int32>(64);
      final all = <int>[];

      for (var told = 64; told == 64;) {
        told = native.contextEnded(pointer, ids, 64);
        all.addAll(ids.asTypedList(told));
      }

      return all;
    });

    for (final id in ended) {
      _playing.remove(id)?.onended?.call();
    }

    if (_playing.isEmpty) {
      _asking?.cancel();
      _asking = null;
    }
  }
}

/// A node of a [NativeAudioContext]'s graph.
class NativeNode implements AudioNode, Finalizable {
  NativeNode._(this.context, this.pointer, {bool held = true}) {
    if (held) {
      _finalizer.attach(this, pointer.cast());
    }
  }

  static final _finalizer = NativeFinalizer(native.nodeRelease);

  /// The context the node belongs to.
  final NativeAudioContext context;

  /// The native node.
  final Pointer<native.Node> pointer;

  @override
  void connect(AudioNode destination) {
    if (destination is! NativeNode || destination.context != context) {
      throw ArgumentError('ENT.NativeNode: the destination belongs to another context.');
    }

    if (native.nodeConnect(pointer, destination.pointer) != 0) {
      throw StateError('ENT.NativeNode: out of memory.');
    }
  }

  @override
  void disconnect([AudioNode? destination]) {
    if (destination == null) {
      native.nodeDisconnect(pointer, nullptr);
      return;
    }

    if (destination is! NativeNode || destination.context != context) {
      throw ArgumentError('ENT.NativeNode: the destination belongs to another context.');
    }

    native.nodeDisconnect(pointer, destination.pointer);
  }
}

/// A parameter of a node.
class NativeParam implements AudioParam {
  NativeParam._(this._node, this._index);

  final NativeNode _node;
  final int _index;

  @override
  double get value => native.paramGet(_node.pointer, _index);

  /// Sets the value now, which also schedules it at the current time, as Web Audio does.
  @override
  set value(double value) {
    _check(native.paramSet(_node.pointer, _index, value));
  }

  /// Approaches [target] from [startTime], by `1 - 1/e` of the remaining distance every [timeConstant] seconds.
  @override
  void setTargetAtTime(double target, double startTime, double timeConstant) {
    if (startTime < 0 || timeConstant < 0) {
      throw RangeError('ENT.NativeParam: setTargetAtTime() takes no negative time.');
    }

    _check(native.paramTarget(_node.pointer, _index, target, startTime, timeConstant));
  }

  /// Ramps linearly from the previous event to [value], reached at [endTime].
  @override
  void linearRampToValueAtTime(double value, double endTime) {
    if (endTime < 0) {
      throw RangeError('ENT.NativeParam: linearRampToValueAtTime() takes no negative time.');
    }

    _check(native.paramRamp(_node.pointer, _index, value, endTime));
  }

  /// `setValueAtTime( value, currentTime )`.
  void _at(double value) {
    _check(native.paramAt(_node.pointer, _index, value, _node.context.currentTime));
  }

  void _check(int result) {
    if (result != 0) {
      throw StateError('ENT.NativeParam: out of memory.');
    }
  }
}

/// A Web Audio `GainNode`.
class NativeGain extends NativeNode implements GainNode {
  NativeGain._(NativeAudioContext context) : super._(context, native.gainCreate(context.pointer)) {
    gain = NativeParam._(this, 0);
  }

  @override
  late final NativeParam gain;
}

/// A Web Audio `AudioBufferSourceNode`.
class NativeBufferSource extends NativeNode implements AudioBufferSourceNode {
  NativeBufferSource._(NativeAudioContext context) : super._(context, native.sourceCreate(context.pointer)) {
    playbackRate = NativeParam._(this, 0);
    detune = NativeParam._(this, 1);
  }

  @override
  late final NativeParam playbackRate;

  @override
  late final NativeParam detune;

  @override
  void Function()? onended;

  NativeBuffer? _buffer;
  bool _streaming = false;
  bool _loop = false;
  double _loopStart = 0;
  double _loopEnd = 0;
  bool _started = false;

  @override
  NativeBuffer? get buffer => _buffer;

  /// Web Audio lets a source's buffer be set only once.
  @override
  set buffer(AudioBuffer? value) {
    if (value == null) {
      if (_buffer != null) {
        throw StateError('ENT.NativeBufferSource: the buffer cannot be removed once set.');
      }

      return;
    }

    if (value is! NativeBuffer) {
      throw ArgumentError('ENT.NativeBufferSource: the buffer is not an NativeBuffer.');
    }

    if (_buffer != null) {
      throw StateError('ENT.NativeBufferSource: the buffer can be set only once.');
    }

    if (_streaming) {
      throw StateError('ENT.NativeBufferSource: a stream source takes no buffer.');
    }

    _buffer = value;
    native.sourceBuffer(pointer, value.pointer);
  }

  @override
  bool get loop => _loop;

  @override
  set loop(bool value) {
    _loop = value;
    _sendLoop();
  }

  @override
  double get loopStart => _loopStart;

  @override
  set loopStart(double value) {
    _loopStart = value;
    _sendLoop();
  }

  @override
  double get loopEnd => _loopEnd;

  @override
  set loopEnd(double value) {
    _loopEnd = value;
    _sendLoop();
  }

  void _sendLoop() {
    native.sourceLoop(pointer, _loop ? 1 : 0, _loopStart, _loopEnd);
  }

  @override
  void start([double when = 0, double offset = 0, double? duration]) {
    if (_started) {
      throw StateError('ENT.NativeBufferSource: start() can be called only once.');
    }

    if (when < 0 || offset < 0 || (duration != null && duration < 0)) {
      throw RangeError('ENT.NativeBufferSource: start() takes no negative time.');
    }

    _started = true;
    context._started(native.nodeId(pointer), this);
    native.sourceStart(pointer, when, offset, duration ?? -1);
  }

  @override
  void stop([double? when]) {
    if (!_started) {
      throw StateError('ENT.NativeBufferSource: stop() needs start() first.');
    }

    if (when != null && when < 0) {
      throw RangeError('ENT.NativeBufferSource: stop() takes no negative time.');
    }

    native.sourceStop(pointer, when ?? 0);
  }
}

/// A Web Audio `AudioListener`: where the context's panners are heard from.
class NativeListener implements AudioContextListener {
  NativeListener._(NativeNode node)
    : positionX = NativeParam._(node, 0),
      positionY = NativeParam._(node, 1),
      positionZ = NativeParam._(node, 2),
      forwardX = NativeParam._(node, 3),
      forwardY = NativeParam._(node, 4),
      forwardZ = NativeParam._(node, 5),
      upX = NativeParam._(node, 6),
      upY = NativeParam._(node, 7),
      upZ = NativeParam._(node, 8);

  @override
  final NativeParam positionX;

  @override
  final NativeParam positionY;

  @override
  final NativeParam positionZ;

  @override
  final NativeParam forwardX;

  @override
  final NativeParam forwardY;

  @override
  final NativeParam forwardZ;

  @override
  final NativeParam upX;

  @override
  final NativeParam upY;

  @override
  final NativeParam upZ;

  /// Sets the position at the current time.
  @override
  void setPosition(double x, double y, double z) {
    positionX._at(x);
    positionY._at(y);
    positionZ._at(z);
  }

  /// Sets the forward and up directions at the current time.
  @override
  void setOrientation(double x, double y, double z, double xUp, double yUp, double zUp) {
    forwardX._at(x);
    forwardY._at(y);
    forwardZ._at(z);
    upX._at(xUp);
    upY._at(yUp);
    upZ._at(zUp);
  }
}

/// A Web Audio `PannerNode`, panning by equal power or, with [panningModel] `'HRTF'`, by measured head responses.
class NativePanner extends NativeNode implements PannerNode {
  NativePanner._(NativeAudioContext context) : super._(context, native.pannerCreate(context.pointer)) {
    positionX = NativeParam._(this, 0);
    positionY = NativeParam._(this, 1);
    positionZ = NativeParam._(this, 2);
    orientationX = NativeParam._(this, 3);
    orientationY = NativeParam._(this, 4);
    orientationZ = NativeParam._(this, 5);
  }

  static const _models = ['linear', 'inverse', 'exponential'];

  @override
  late final NativeParam positionX;

  @override
  late final NativeParam positionY;

  @override
  late final NativeParam positionZ;

  @override
  late final NativeParam orientationX;

  @override
  late final NativeParam orientationY;

  @override
  late final NativeParam orientationZ;

  String _panningModel = 'equalpower';
  String _distanceModel = 'inverse';
  double _refDistance = 1;
  double _maxDistance = 10000;
  double _rolloffFactor = 1;
  double _coneInnerAngle = 360;
  double _coneOuterAngle = 360;
  double _coneOuterGain = 0;

  @override
  String get panningModel => _panningModel;

  @override
  set panningModel(String value) {
    if (value != 'equalpower' && value != 'HRTF') {
      throw ArgumentError.value(value, 'panningModel');
    }

    if (value == _panningModel) {
      return;
    }

    if (native.pannerModel(pointer, value == 'HRTF' ? 1 : 0) != 0) {
      throw StateError('ENT.NativePanner: out of memory.');
    }

    _panningModel = value;
  }

  @override
  String get distanceModel => _distanceModel;

  @override
  set distanceModel(String value) {
    if (!_models.contains(value)) {
      throw ArgumentError.value(value, 'distanceModel');
    }

    _distanceModel = value;
    _send();
  }

  @override
  double get refDistance => _refDistance;

  @override
  set refDistance(double value) {
    if (value < 0) {
      throw RangeError('ENT.NativePanner: refDistance cannot be negative.');
    }

    _refDistance = value;
    _send();
  }

  @override
  double get maxDistance => _maxDistance;

  @override
  set maxDistance(double value) {
    if (value <= 0) {
      throw RangeError('ENT.NativePanner: maxDistance must be positive.');
    }

    _maxDistance = value;
    _send();
  }

  @override
  double get rolloffFactor => _rolloffFactor;

  @override
  set rolloffFactor(double value) {
    if (value < 0) {
      throw RangeError('ENT.NativePanner: rolloffFactor cannot be negative.');
    }

    _rolloffFactor = value;
    _send();
  }

  @override
  double get coneInnerAngle => _coneInnerAngle;

  @override
  set coneInnerAngle(double value) {
    _coneInnerAngle = value;
    _send();
  }

  @override
  double get coneOuterAngle => _coneOuterAngle;

  @override
  set coneOuterAngle(double value) {
    _coneOuterAngle = value;
    _send();
  }

  @override
  double get coneOuterGain => _coneOuterGain;

  @override
  set coneOuterGain(double value) {
    if (value < 0 || value > 1) {
      throw StateError('ENT.NativePanner: coneOuterGain must be between 0 and 1.');
    }

    _coneOuterGain = value;
    _send();
  }

  void _send() {
    native.pannerSet(
      pointer,
      _models.indexOf(_distanceModel),
      _refDistance,
      _maxDistance,
      _rolloffFactor,
      _coneInnerAngle,
      _coneOuterAngle,
      _coneOuterGain,
    );
  }

  /// Sets the position at the current time.
  @override
  void setPosition(double x, double y, double z) {
    positionX._at(x);
    positionY._at(y);
    positionZ._at(z);
  }

  /// Sets the direction the source faces at the current time.
  @override
  void setOrientation(double x, double y, double z) {
    orientationX._at(x);
    orientationY._at(y);
    orientationZ._at(z);
  }
}

/// A Web Audio `AnalyserNode`: passes its input through and analyses its frequencies.
class NativeAnalyser extends NativeNode implements AnalyserNode {
  NativeAnalyser._(NativeAudioContext context) : super._(context, native.analyserCreate(context.pointer));

  int _fftSize = 2048;
  double _smoothingTimeConstant = 0.8;
  double _minDecibels = -100;
  double _maxDecibels = -30;

  /// The FFT size: a power of two from 32 to 32768.
  @override
  int get fftSize => _fftSize;

  @override
  set fftSize(int value) {
    if (value < 32 || value > 32768 || value & (value - 1) != 0) {
      throw RangeError('ENT.NativeAnalyser: fftSize must be a power of two from 32 to 32768.');
    }

    _check(native.analyserSize(pointer, value));
    _fftSize = value;
  }

  @override
  int get frequencyBinCount => _fftSize ~/ 2;

  /// How much of the previous analysis each new one keeps, from 0 to 1.
  @override
  double get smoothingTimeConstant => _smoothingTimeConstant;

  @override
  set smoothingTimeConstant(double value) {
    if (value < 0 || value > 1) {
      throw RangeError('ENT.NativeAnalyser: smoothingTimeConstant must be between 0 and 1.');
    }

    _smoothingTimeConstant = value;
  }

  /// The decibels that [getByteFrequencyData] maps to 0.
  @override
  double get minDecibels => _minDecibels;

  @override
  set minDecibels(double value) {
    if (value >= _maxDecibels) {
      throw RangeError('ENT.NativeAnalyser: minDecibels must be below maxDecibels.');
    }

    _minDecibels = value;
  }

  /// The decibels that [getByteFrequencyData] maps to 255.
  @override
  double get maxDecibels => _maxDecibels;

  @override
  set maxDecibels(double value) {
    if (value <= _minDecibels) {
      throw RangeError('ENT.NativeAnalyser: maxDecibels must be above minDecibels.');
    }

    _maxDecibels = value;
  }

  /// Copies the magnitude of each frequency, scaled from [minDecibels] to [maxDecibels] into 0 to 255, into [array].
  @override
  void getByteFrequencyData(Uint8List array) {
    using((arena) {
      final out = arena<Uint8>(array.length);

      _check(native.analyserBytes(pointer, _smoothingTimeConstant, _minDecibels, _maxDecibels, out, array.length));
      array.setAll(0, out.asTypedList(array.length).take(frequencyBinCount));
    });
  }

  /// Copies the magnitude of each frequency in decibels into [array].
  @override
  void getFloatFrequencyData(Float32List array) {
    using((arena) {
      final out = arena<Float>(array.length);

      _check(native.analyserDecibels(pointer, _smoothingTimeConstant, out, array.length));
      array.setAll(0, out.asTypedList(array.length).take(frequencyBinCount));
    });
  }

  void _check(int result) {
    if (result != 0) {
      throw StateError('ENT.NativeAnalyser: out of memory.');
    }
  }
}
