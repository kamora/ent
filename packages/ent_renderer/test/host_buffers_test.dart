import 'package:ent_renderer/gpu.dart' as gpu;
import 'package:ent_renderer/src/host_buffers.dart';
import 'package:flutter_test/flutter_test.dart';

// How HostBuffers.timing measures the GPU time of frames, on a clock the test sets and with command buffers the test
// completes itself.

// A context the timing never touches.
class FakeContext implements gpu.GpuContext {
  @override
  dynamic noSuchMethod(Invocation invocation) {
    return super.noSuchMethod(invocation);
  }
}

// A command buffer whose completion the test reports with [complete].
class FakeCommands implements gpu.CommandBuffer {
  gpu.CompletionCallback? _done;

  void complete() {
    _done!(true);
  }

  @override
  void submit({gpu.CompletionCallback? completionCallback}) {
    _done = completionCallback;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    return super.noSuchMethod(invocation);
  }
}

// Milliseconds on the test's clock.
var now = 0;

HostBuffers buffers() {
  now = 0;
  return HostBuffers(FakeContext(), clock: () => Duration(milliseconds: now));
}

// Submits a command buffer at [at] ms and returns it.
FakeCommands submit(HostBuffers buffers, int at) {
  now = at;
  final commands = FakeCommands();
  buffers.submit(commands);
  return commands;
}

// Completes [commands] at [at] ms.
void complete(FakeCommands commands, int at) {
  now = at;
  commands.complete();
}

void main() {
  test('nothing is measured before the GPU finishes a frame', () {
    final b = buffers();
    submit(b, 0);
    b.next();
    expect(b.timing.last, isNull);
    expect(b.timing.average, isNull);
  });

  test('a frame the GPU finishes before the next is submitted counts from its first submit', () {
    final b = buffers();
    final first = submit(b, 0);
    final second = submit(b, 4);
    complete(first, 5);
    complete(second, 10);
    b.next();
    expect(b.timing.last, const Duration(milliseconds: 10));

    // The GPU sat idle from 10 to 30 ms, waiting for the CPU: that wait is not GPU time.
    final third = submit(b, 30);
    b.next();
    complete(third, 33);
    expect(b.timing.last, const Duration(milliseconds: 3));
  });

  test('while the GPU is behind, a frame counts from the end of the frame before', () {
    final b = buffers();
    final first = submit(b, 0);
    b.next();
    final second = submit(b, 2);
    b.next();
    complete(first, 40);
    expect(b.timing.last, const Duration(milliseconds: 40));
    complete(second, 75);
    expect(b.timing.last, const Duration(milliseconds: 35));
    expect(b.timing.average, const Duration(microseconds: 37500));
  });

  test('a frame that submits nothing is not measured', () {
    final b = buffers();
    final first = submit(b, 0);
    b.next();
    complete(first, 8);
    b.next();
    expect(b.timing.last, const Duration(milliseconds: 8));
    expect(b.timing.average, const Duration(milliseconds: 8));
  });

  test('the average covers the last 30 frames', () {
    final b = buffers();
    for (var k = 0; k < 40; k++) {
      final commands = submit(b, 100 * k);
      b.next();
      complete(commands, 100 * k + (k < 10 ? 50 : 10));
    }

    expect(b.timing.last, const Duration(milliseconds: 10));
    expect(b.timing.average, const Duration(milliseconds: 10));
  });
}
