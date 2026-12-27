// The native functions of src/ent_audio.c, which the build hook compiles into this asset.
@DefaultAsset('package:ent_audio/src/bindings.dart')
library;

import 'dart:ffi';

/// A native buffer (`ent_buffer`).
final class Buffer extends Opaque {}

/// A native context (`ent_context`).
final class Context extends Opaque {}

/// A native node (`ent_node`).
final class Node extends Opaque {}

@Native<Pointer<Buffer> Function(Uint32, Uint64, Uint32)>(symbol: 'ent_buffer_create')
external Pointer<Buffer> bufferCreate(int channels, int length, int rate);

@Native<Int Function(Pointer<Void>, Size, Uint32, Pointer<Pointer<Buffer>>)>(symbol: 'ent_buffer_decode')
external int bufferDecode(Pointer<Void> data, int size, int rate, Pointer<Pointer<Buffer>> out);

@Native<Void Function(Pointer<Buffer>)>(symbol: 'ent_buffer_retain')
external void bufferRetain(Pointer<Buffer> buffer);

@Native<Pointer<Float> Function(Pointer<Buffer>)>(symbol: 'ent_buffer_data')
external Pointer<Float> bufferData(Pointer<Buffer> buffer);

@Native<Uint32 Function(Pointer<Buffer>)>(symbol: 'ent_buffer_channels')
external int bufferChannels(Pointer<Buffer> buffer);

@Native<Uint32 Function(Pointer<Buffer>)>(symbol: 'ent_buffer_rate')
external int bufferRate(Pointer<Buffer> buffer);

@Native<Uint64 Function(Pointer<Buffer>)>(symbol: 'ent_buffer_length')
external int bufferLength(Pointer<Buffer> buffer);

/// How many native buffers are alive.
@Native<Int64 Function()>(symbol: 'ent_buffer_count')
external int bufferCount();

/// Drops one hold on a buffer.
final Pointer<NativeFinalizerFunction> bufferRelease = Native.addressOf<NativeFinalizerFunction>(_bufferRelease);

@Native<Void Function(Pointer<Void>)>(symbol: 'ent_buffer_release')
external void _bufferRelease(Pointer<Void> pointer);

@Native<Pointer<Context> Function(Uint32, Uint32)>(symbol: 'ent_context_create')
external Pointer<Context> contextCreate(int rate, int channels);

/// Writes into [ids] the ids of up to [count] sources that have ended since the last call, and returns how many.
@Native<Uint32 Function(Pointer<Context>, Pointer<Int32>, Uint32)>(symbol: 'ent_context_ended')
external int contextEnded(Pointer<Context> context, Pointer<Int32> ids, int count);

/// Drops the Dart hold on a context.
final Pointer<NativeFinalizerFunction> contextRelease = Native.addressOf<NativeFinalizerFunction>(_contextRelease);

@Native<Void Function(Pointer<Void>)>(symbol: 'ent_context_release')
external void _contextRelease(Pointer<Void> pointer);

@Native<Pointer<Node> Function(Pointer<Context>)>(symbol: 'ent_context_destination')
external Pointer<Node> contextDestination(Pointer<Context> context);

@Native<Double Function(Pointer<Context>)>(symbol: 'ent_context_time')
external double contextTime(Pointer<Context> context);

@Native<Void Function(Pointer<Context>, Pointer<Float>, Uint32)>(symbol: 'ent_context_render')
external void contextRender(Pointer<Context> context, Pointer<Float> out, int quanta);

/// Drops the Dart handle of a node.
final Pointer<NativeFinalizerFunction> nodeRelease = Native.addressOf<NativeFinalizerFunction>(_nodeRelease);

@Native<Void Function(Pointer<Void>)>(symbol: 'ent_node_release')
external void _nodeRelease(Pointer<Void> pointer);

/// How many nodes a context holds, its destination and listener included.
@Native<Uint32 Function(Pointer<Context>)>(symbol: 'ent_context_nodes')
external int contextNodes(Pointer<Context> context);

@Native<Int32 Function(Pointer<Node>)>(symbol: 'ent_node_id')
external int nodeId(Pointer<Node> node);

@Native<Int Function(Pointer<Node>, Pointer<Node>)>(symbol: 'ent_node_connect')
external int nodeConnect(Pointer<Node> node, Pointer<Node> destination);

@Native<Void Function(Pointer<Node>, Pointer<Node>)>(symbol: 'ent_node_disconnect')
external void nodeDisconnect(Pointer<Node> node, Pointer<Node> destination);

@Native<Int Function(Pointer<Node>, Int32, Double)>(symbol: 'ent_param_set')
external int paramSet(Pointer<Node> node, int param, double value);

@Native<Int Function(Pointer<Node>, Int32, Double, Double)>(symbol: 'ent_param_ramp')
external int paramRamp(Pointer<Node> node, int param, double value, double end);

@Native<Int Function(Pointer<Node>, Int32, Double, Double, Double)>(symbol: 'ent_param_target')
external int paramTarget(Pointer<Node> node, int param, double target, double start, double constant);

@Native<Int Function(Pointer<Node>, Int32, Double, Double)>(symbol: 'ent_param_at')
external int paramAt(Pointer<Node> node, int param, double value, double time);

@Native<Pointer<Node> Function(Pointer<Context>)>(symbol: 'ent_context_listener')
external Pointer<Node> contextListener(Pointer<Context> context);

@Native<Pointer<Node> Function(Pointer<Context>)>(symbol: 'ent_panner_create')
external Pointer<Node> pannerCreate(Pointer<Context> context);

@Native<Void Function(Pointer<Node>, Int32, Double, Double, Double, Double, Double, Double)>(symbol: 'ent_panner_set')
external void pannerSet(
  Pointer<Node> node,
  int model,
  double ref,
  double max,
  double rolloff,
  double inner,
  double outer,
  double gain,
);

@Native<Pointer<Node> Function(Pointer<Context>)>(symbol: 'ent_gain_create')
external Pointer<Node> gainCreate(Pointer<Context> context);

@Native<Double Function(Pointer<Node>, Int32)>(symbol: 'ent_param_get')
external double paramGet(Pointer<Node> node, int param);

@Native<Pointer<Node> Function(Pointer<Context>)>(symbol: 'ent_source_create')
external Pointer<Node> sourceCreate(Pointer<Context> context);

@Native<Void Function(Pointer<Node>, Pointer<Buffer>)>(symbol: 'ent_source_buffer')
external void sourceBuffer(Pointer<Node> node, Pointer<Buffer> buffer);

@Native<Int Function(Pointer<Node>, Pointer<Uint8>, Size)>(symbol: 'ent_source_stream')
external int sourceStream(Pointer<Node> node, Pointer<Uint8> data, int size);

@Native<Void Function(Pointer<Node>, Int32, Double, Double)>(symbol: 'ent_source_loop')
external void sourceLoop(Pointer<Node> node, int loop, double start, double end);

@Native<Void Function(Pointer<Node>, Double, Double, Double)>(symbol: 'ent_source_start')
external void sourceStart(Pointer<Node> node, double when, double offset, double duration);

@Native<Void Function(Pointer<Node>, Double)>(symbol: 'ent_source_stop')
external void sourceStop(Pointer<Node> node, double when);

@Native<Pointer<Node> Function(Pointer<Context>)>(symbol: 'ent_analyser_create')
external Pointer<Node> analyserCreate(Pointer<Context> context);

@Native<Int Function(Pointer<Node>, Uint32)>(symbol: 'ent_analyser_size')
external int analyserSize(Pointer<Node> node, int size);

@Native<Int Function(Pointer<Node>, Double, Pointer<Float>, Uint32)>(symbol: 'ent_analyser_decibels')
external int analyserDecibels(Pointer<Node> node, double smoothing, Pointer<Float> out, int count);

@Native<Int Function(Pointer<Node>, Double, Double, Double, Pointer<Uint8>, Uint32)>(symbol: 'ent_analyser_bytes')
external int analyserBytes(Pointer<Node> node, double smoothing, double min, double max, Pointer<Uint8> out, int count);

@Native<Pointer<Context> Function()>(symbol: 'ent_context_open')
external Pointer<Context> contextOpen();

@Native<Uint32 Function(Pointer<Context>)>(symbol: 'ent_context_rate')
external int contextRate(Pointer<Context> context);

@Native<Uint32 Function(Pointer<Context>)>(symbol: 'ent_context_channels')
external int contextChannels(Pointer<Context> context);

/// A native HRTF database (`ent_hrtf`).
final class Hrtf extends Opaque {}

@Native<Pointer<Hrtf> Function(Uint32)>(symbol: 'ent_hrtf_create')
external Pointer<Hrtf> hrtfCreate(int rate);

@Native<Void Function(Pointer<Hrtf>)>(symbol: 'ent_hrtf_free')
external void hrtfFree(Pointer<Hrtf> hrtf);

@Native<Uint32 Function(Pointer<Hrtf>)>(symbol: 'ent_hrtf_fft_size')
external int hrtfFftSize(Pointer<Hrtf> hrtf);

@Native<Float Function(Pointer<Hrtf>, Uint32, Uint32, Uint32, Pointer<Float>)>(symbol: 'ent_hrtf_read')
external double hrtfRead(Pointer<Hrtf> hrtf, int elevation, int azimuth, int ear, Pointer<Float> out);

@Native<Int Function(Pointer<Node>, Int32)>(symbol: 'ent_panner_model')
external int pannerModel(Pointer<Node> node, int hrtf);
