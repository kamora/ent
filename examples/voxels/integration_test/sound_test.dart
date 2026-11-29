import 'package:ent_audio/ent_audio.dart';
import 'package:ent_flutter/ent_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:voxels/main.dart';

// The blast's sound inside the app, on its output device, at a master volume of 0 so the test is silent: the device
// context opens in the sandboxed app, a blast plays a PositionalAudio where it lands, and it is gone once played.

/// The first test's context, which the second must not be handed again.
NativeAudioContext? first;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a blast plays its sound where it lands', (tester) async {
    await tester.runAsync(() async {
      NativeAudioContext.install();

      final landscape = Landscape(await FlutterGpuRenderer.create(antialias: true));
      final blasts = landscape.blasts!;
      final context = blasts.listener.context as NativeAudioContext;

      first = context;
      blasts.listener.setMasterVolume(0);
      landscape.world.updateMatrixWorld();

      // The camera aims the click, so its matrix must be current without a frame having been drawn.
      landscape.camera.updateMatrixWorld();

      final start = context.currentTime;
      final voxels = landscape.blast(Vector2(0, -0.3));
      final sounds = landscape.world.children.whereType<PositionalAudio>().toList();

      expect(context.playing, isTrue);
      expect(voxels, greaterThan(0));
      expect(sounds, hasLength(1));
      expect(sounds.single.isPlaying, isTrue);

      var time = Duration.zero;

      for (var k = 0; k < 120; k++) {
        time += const Duration(microseconds: 16667);
        landscape.game.frame(time);
        await Future<void>.delayed(const Duration(milliseconds: 16));
      }

      expect(context.currentTime - start, greaterThan(1.5));
      expect(sounds.single.isPlaying, isFalse);
      expect(landscape.world.children.whereType<PositionalAudio>(), isEmpty);

      context.close();

      // ent keeps the context it made; a closed one must not be handed to the next listener.
      AudioContext.setContext(null);
    });
  });

  testWidgets('a rocket whooshes while it flies and goes quiet when it bursts', (tester) async {
    await tester.runAsync(() async {
      NativeAudioContext.install();

      final landscape = Landscape(await FlutterGpuRenderer.create(antialias: true));
      final blasts = landscape.blasts!;
      final context = blasts.listener.context as NativeAudioContext;

      expect(context, isNot(same(first)));
      blasts.listener.setMasterVolume(0);
      landscape.world.updateMatrixWorld();
      landscape.camera.updateMatrixWorld();

      final rocket = landscape.launch(Vector2(0.2, -0.05))!;
      final whoosh = rocket.children.whereType<PositionalAudio>().single;

      expect(whoosh.isPlaying, isTrue);
      expect(whoosh.loop, isTrue);

      var time = Duration.zero;

      while (landscape.rockets.isNotEmpty && time < const Duration(seconds: 3)) {
        time += const Duration(microseconds: 16667);
        landscape.game.frame(time);
        await Future<void>.delayed(const Duration(milliseconds: 16));
      }

      expect(landscape.rockets, isEmpty);
      expect(whoosh.isPlaying, isFalse);
      expect(rocket.children.whereType<PositionalAudio>(), isEmpty);
      expect(landscape.world.children.whereType<PositionalAudio>(), hasLength(1), reason: 'the blast');

      context.close();

      // ent keeps the context it made; a closed one must not be handed to the next listener.
      AudioContext.setContext(null);
    });
  });
}
