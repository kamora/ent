import 'package:ent_flutter/ent_flutter.dart' show BasicShadowMap, MeshBasicMaterial;
import 'package:ent_opengl/ent_opengl.dart' show OpenGLRenderer;
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart' show MediaQuery, MediaQueryData, SizedBox, debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:voxels/main.dart';

// Measures the live game's frame time and rate over its first 10 s after a 3 s start, in one variant per run
// (--dart-define=VARIANT=shipped, auto, no-shadows, basic, no-aa, ratio-1, map-1024 or basic-shadows); `auto` lets the
// renderer pick its quality level first, as the app does; `split` times the game step and the render alone instead, at
// full size and at pixel ratio 0.1, with and without shadows. Run it with
// `flutter drive --profile --driver test_driver/perf.dart --target integration_test/perf_test.dart`.

const variant = String.fromEnvironment('VARIANT', defaultValue: 'shipped');

// The median of [ms], to a tenth.
String median(List<double> ms) {
  return (List.of(ms)..sort())[ms.length ~/ 2].toStringAsFixed(1);
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('frame rate', (tester) async {
    binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
    final landscape = (await tester.runAsync(
      () async => Landscape(variant == 'no-aa' ? await OpenGLRenderer.create() : await createRenderer()),
    ))!;

    if (variant == 'auto') {
      landscape.renderer.autoQuality = true;
    }

    if (variant == 'no-shadows') {
      landscape.renderer.shadowMap.enabled = false;
    }

    if (variant == 'basic') {
      landscape.scene.overrideMaterial = MeshBasicMaterial();
    }

    if (variant == 'map-1024') {
      landscape.sun.shadow.mapSize.set(1024, 1024);
    }

    if (variant == 'basic-shadows') {
      landscape.renderer.shadowMap.type = BasicShadowMap;
    }

    if (variant == 'split') {
      await tester.runAsync(() async {
        final renderer = landscape.renderer;
        final ratio = tester.view.devicePixelRatio;
        final size = tester.view.physicalSize / ratio;
        renderer.setSize(size.width, size.height);
        landscape.camera
          ..aspect = size.width / size.height
          ..updateProjectionMatrix();
        final times = <String, List<double>>{};
        var time = Duration.zero;

        for (var round = 0; round < 3; round++) {
          for (final (name, r, shadows) in [
            ('full', ratio, true),
            ('tiny', 0.1, true),
            ('no-shadows-full', ratio, false),
            ('no-shadows-tiny', 0.1, false),
          ]) {
            renderer
              ..setPixelRatio(r)
              ..shadowMap.enabled = shadows;
            final step = <double>[];
            final render = <double>[];

            for (var k = 0; k < 14; k++) {
              time += const Duration(microseconds: 16667);
              final watch = Stopwatch()..start();
              landscape.game.frame(time);
              final stepped = watch.elapsedMicroseconds / 1000;
              watch.reset();
              renderer.render(landscape.scene, landscape.camera);

              // The first frames after a switch make targets and pipelines.
              if (k >= 4) {
                step.add(stepped);
                render.add(watch.elapsedMicroseconds / 1000);
              }
            }

            await renderer.frame!.read();
            (times['step'] ??= []).addAll(step);
            (times[name] ??= []).addAll(render);
            debugPrint('PERF round $round $name render ${median(render)} step ${median(step)}');
          }
        }

        for (final MapEntry(:key, :value) in times.entries) {
          debugPrint('PERF split $key median ${median(value)}');
        }
      });
      return;
    }

    var frames = 0;
    landscape.game.everyFrame((_) => frames++);
    final data = MediaQueryData.fromView(tester.view);
    await tester.pumpWidget(
      MediaQuery(data: variant == 'ratio-1' ? data.copyWith(devicePixelRatio: 1) : data, child: App(landscape)),
    );
    // With autoQuality the timing starts 3 s after the renderer's test round.
    final round = Stopwatch()..start();

    while (landscape.testing && round.elapsed < const Duration(seconds: 30)) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    }

    round.stop();
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 3)));

    final timings = <FrameTiming>[];

    void collect(List<FrameTiming> t) {
      timings.addAll(t);
    }

    SchedulerBinding.instance.addTimingsCallback(collect);
    frames = 0;
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 10)));
    SchedulerBinding.instance.removeTimingsCallback(collect);
    final build = [for (final t in timings) t.buildDuration.inMicroseconds / 1000]..sort();
    debugPrint(
      'PERF $variant ${landscape.renderer.quality.name} ${landscape.renderer.drawingPixelRatio} '
      'round=${round.elapsedMilliseconds} fps=${(frames / 10).toStringAsFixed(1)} '
      'frame median=${build[build.length ~/ 2].toStringAsFixed(1)} p90=${build[build.length * 9 ~/ 10].toStringAsFixed(1)}',
    );
    await tester.pumpWidget(const SizedBox());
  });
}
