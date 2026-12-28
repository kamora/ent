// Host-visible memory for per-frame data (uniforms, generated indices), recycled only after the GPU has finished
// with it. Flutter GPU's HostBuffer cycles through 4 frames, one per reset(), and the GPU reads its memory at
// execution: a fifth reset while an earlier frame is still in flight rewrites what that frame's draws are about
// to read (it also adds a block on every overflow and never reuses it). Here each frame writes into blocks of its
// own, which return to a capped pool when every command buffer submitted with them has completed
// (docs/flutter-gpu.md, Host buffers).

import 'dart:async';
import 'dart:typed_data';

import 'package:ent_renderer/gpu.dart' as gpu;

// One frame's blocks and its command buffers in flight.
class _Frame {
  final List<gpu.DeviceBuffer> blocks = [];

  // What to release once the frame is finished ([HostBuffers.retire]).
  final List<void Function()> retired = [];

  int flight = 0;

  bool ended = false;

  // When its first command buffer was submitted and when the GPU finished them all, on HostBuffers' clock.
  Duration? submitted;

  Duration? done;
}

/// How long the GPU takes to draw a renderer's frames: for each frame, from submitting its first command buffer (or
/// from the GPU finishing the frame before, if that came later) until the GPU has finished it. While the GPU is the
/// slower side, it is the time the GPU spends on each frame; while the CPU is, the time also holds any wait of the GPU
/// for the CPU between the frame's command buffers. Showing the frame on screen is not counted. Times are as precise
/// as the renderer learns of completion.
class GpuTiming {
  GpuTiming._();

  // How many of the last frames [average] covers.
  static const int _window = 30;

  final List<Duration> _times = [];

  /// The GPU time of the last frame the GPU finished, or null before the first.
  Duration? get last {
    return _times.lastOrNull;
  }

  /// The mean GPU time of the last 30 frames the GPU finished, or null before the first.
  Duration? get average {
    if (_times.isEmpty) {
      return null;
    }

    return _times.reduce((a, b) => a + b) ~/ _times.length;
  }

  void _add(Duration time) {
    _times.add(time);
    if (_times.length > _window) {
      _times.removeAt(0);
    }
  }
}

/// A bump allocator over pooled host-visible blocks, one frame at a time: [emplace] writes the current frame's
/// data, [submit] submits a command buffer that reads it, [next] ends the frame.
class HostBuffers {
  /// Creates buffers over [context]; [clock] gives the time [timing] measures with (a running stopwatch's by default).
  HostBuffers(this._context, {Duration Function()? clock}) : _clock = clock ?? _watch;

  /// The length of each block; larger data gets a buffer of its own, dropped after its frame.
  static const int block = 64 * 1024;

  // The most free blocks kept for later frames; the rest are released.
  static const int _spare = 64;

  final gpu.GpuContext _context;

  final List<gpu.DeviceBuffer> _free = [];

  final Duration Function() _clock;

  // When the GPU finished the last frame it finished.
  Duration? _done;

  /// The GPU time of the frames ended so far.
  final GpuTiming timing = GpuTiming._();

  _Frame _frame = _Frame();

  int _offset = 0;

  /// The current frame's number: a view [emplace] returns stays valid while it is unchanged.
  int frame = 0;

  // The command buffers submitted and not completed yet, across frames, and the completer [idle] handed out.
  int _pending = 0;

  Completer<void>? _idle;

  /// Completes when every command buffer submitted so far has completed. A readback must wait for it: on some
  /// Vulkan drivers (the Galaxy S10's Mali-G76) a texture read back right after a submit misses the GPU's writes.
  Future<void> idle() {
    if (_pending == 0) {
      return Future.value();
    }

    return (_idle ??= Completer<void>()).future;
  }

  /// Whether [view] lies in a block of the current frame (the reuse check of [UniformBlock]).
  bool holds(gpu.BufferView view) {
    return _frame.blocks.any((block) => identical(block, view.buffer));
  }

  /// Copies [bytes] into the current frame, aligned for a uniform binding, and returns the view.
  gpu.BufferView emplace(ByteData bytes) {
    final length = bytes.lengthInBytes;
    final align = _context.minimumUniformByteAlignment;
    var offset = (_offset + align - 1) ~/ align * align;

    if (length > block) {
      final buffer = _context.createDeviceBuffer(gpu.StorageMode.hostVisible, length);
      _frame.blocks.add(buffer);
      _write(buffer, bytes, 0);
      return gpu.BufferView(buffer, offsetInBytes: 0, lengthInBytes: length);
    }

    if (_frame.blocks.isEmpty || _frame.blocks.last.sizeInBytes != block || offset + length > block) {
      _frame.blocks.add(
        _free.isEmpty ? _context.createDeviceBuffer(gpu.StorageMode.hostVisible, block) : _free.removeLast(),
      );
      offset = 0;
    }

    _write(_frame.blocks.last, bytes, offset);
    _offset = offset + length;
    return gpu.BufferView(_frame.blocks.last, offsetInBytes: offset, lengthInBytes: length);
  }

  /// Runs [release] once the current frame is ended and the GPU has finished it, and so every frame before it: for
  /// something the frames read that must not be reused sooner, such as a texture replaced by a newer upload.
  void retire(void Function() release) {
    _frame.retired.add(release);
  }

  /// Ends the current frame: its blocks return to the pool now if nothing that reads them is in flight, else when
  /// the last such command buffer completes.
  void next() {
    final frame = _frame..ended = true;
    _frame = _Frame();
    _offset = 0;
    this.frame++;

    if (frame.flight == 0) {
      _finish(frame);
    }
  }

  /// Submits [commands], which read the current frame's data, with [done] as the completion callback.
  void submit(gpu.CommandBuffer commands, [gpu.CompletionCallback? done]) {
    final frame = _frame
      ..flight += 1
      ..submitted ??= _clock();
    _pending += 1;
    commands.submit(
      completionCallback: (success) {
        frame.flight -= 1;
        _pending -= 1;

        if (frame.flight == 0) {
          frame.done = _clock();
          if (frame.ended) {
            _finish(frame);
          }
        }

        if (_pending == 0) {
          _idle?.complete();
          _idle = null;
        }

        done?.call(success);
      },
    );
  }

  // Releases the blocks of [frame], ended and finished by the GPU, and adds its GPU time to [timing] if it submitted
  // anything. Frames finish in order: the GPU completes command buffers in the order they were submitted.
  void _finish(_Frame frame) {
    _release(frame);

    final submitted = frame.submitted;
    if (submitted == null) {
      return;
    }

    final done = frame.done;
    if (done == null) {
      return;
    }

    // The GPU starts on a frame once it is submitted and the frame before is finished.
    final previous = _done ?? submitted;
    timing._add(done - (previous > submitted ? previous : submitted));
    _done = done;
  }

  void _release(_Frame frame) {
    for (final buffer in frame.blocks) {
      if (buffer.sizeInBytes == block && _free.length < _spare) {
        _free.add(buffer);
      }
    }

    frame.blocks.clear();
    for (final release in frame.retired) {
      release();
    }

    frame.retired.clear();
  }

  static final Stopwatch _stopwatch = Stopwatch()..start();

  static Duration _watch() {
    return _stopwatch.elapsed;
  }

  static void _write(gpu.DeviceBuffer buffer, ByteData bytes, int offset) {
    if (!buffer.overwrite(bytes, destinationOffsetInBytes: offset)) {
      throw StateError('HostBuffers: writing ${bytes.lengthInBytes} bytes at $offset failed.');
    }
  }
}
