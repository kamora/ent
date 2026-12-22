import 'package:ent_audio/ent_audio.dart';
import 'package:ent_audio/src/bindings.dart' as native;
import 'package:test/test.dart';

// The native side frees what Dart drops: a node once Dart no longer references it and it can no longer be heard, a
// buffer once neither Dart nor a source holds it. Dart's garbage collector runs the finalizers on its own schedule, so
// each test makes garbage until they have run, for at most 5 s.

/// Where [collect] keeps its garbage for a while, about 25 MB at most: lists that outlive a few young collections, so
/// the collector also sweeps its old generation, where a node that played for a while has moved.
final garbage = List<List<int>?>.filled(32, null);

/// Makes garbage until [done] holds, for at most 5 s; returns whether it held.
Future<bool> collect(bool Function() done) async {
  final end = DateTime.now().add(const Duration(seconds: 5));
  var k = 0;

  while (!done()) {
    if (DateTime.now().isAfter(end)) {
      return false;
    }

    garbage[k++ % garbage.length] = List<int>.filled(100000, k);
    await Future<void>.delayed(Duration.zero);
  }

  return true;
}

void main() {
  late NativeAudioContext context;

  setUp(() {
    context = NativeAudioContext.offline();
  });

  tearDown(() {
    context.close();
  });

  // How many nodes the context holds.
  int nodes() {
    return native.contextNodes(context.pointer);
  }

  test('dropped nodes are freed', () async {
    final base = nodes();

    // Gains, panners and unplayed sources that nothing references once this returns.
    void make() {
      for (var k = 0; k < 100; k++) {
        context
          ..createGain().connect(context.destination)
          ..createPanner()
          ..createBufferSource();
      }
    }

    make();
    expect(nodes(), base + 300);
    expect(await collect(() => nodes() == base), isTrue, reason: '${nodes() - base} nodes left');
  });

  test('a dropped source stays while it plays, and goes once it has ended', () async {
    final base = nodes();

    // A source playing a tenth of a second, and a gain whose freeing shows the finalizers have run.
    void make() {
      context.createBufferSource()
        ..buffer = context.createBuffer(1, 4800, 48000)
        ..connect(context.destination)
        ..start();
      context.createGain();
    }

    make();
    expect(nodes(), base + 2);
    context.render(128);

    expect(await collect(() => nodes() == base + 1), isTrue, reason: 'the unplayed gain is freed');
    expect(nodes(), base + 1, reason: 'the playing source stays');

    // Past its end: once its onended has run, nothing holds it.
    context.render(9600);
    expect(await collect(() => nodes() == base), isTrue, reason: 'the ended source is freed');
  });

  test('dropped buffers are freed', () async {
    // Every test file shares the count, so it allows 100 buffers of others either way.
    final before = native.bufferCount();
    final held = [for (var k = 0; k < 1000; k++) context.createBuffer(1, 128, 48000)];
    expect(native.bufferCount(), greaterThanOrEqualTo(before + 900), reason: 'held buffers are counted');

    held.clear();
    expect(
      await collect(() => native.bufferCount() <= before + 100),
      isTrue,
      reason: '${native.bufferCount() - before} buffers left',
    );
  });
}
