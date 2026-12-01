import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:ent_flutter/ent_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

// single.vox from the repository's fixtures/vox/.
final vox = base64Decode(
  'Vk9YIJYAAABNQUlOAAAAAGQAAABTSVpFDAAAAAAAAAAEAAAAAwAAAAIAAABYWVpJQAAAAAAAAAAPAAAAAAAABQEAAAUCAAAFAwAABQABAAUBAQAFAgEACQMBAAUAAgAFAQIABQICAAUDAgAFAAABBQEAAQUAAQHI',
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a voxel world and a VOX model drawn with the hosted ent', (tester) async {
    final path = await tester.runAsync(() async {
      final renderer = await FlutterGpuRenderer.create();
      renderer.setSize(640, 400);

      const size = 64;
      final heights = Uint8List(size * size * 4);
      final colors = Uint8List(size * size * 4);

      for (var r = 0; r < size; r++) {
        for (var c = 0; c < size; c++) {
          final h = (110 + 50 * math.sin(c / 7) + 40 * math.cos(r / 9)).round().clamp(0, 255);
          heights[(r * size + c) * 4] = h;
          colors.setRange(
            (r * size + c) * 4,
            (r * size + c) * 4 + 3,
            h > 150
                ? [240, 240, 240]
                : h > 100
                ? [100, 170, 70]
                : [140, 110, 70],
          );
        }
      }

      final world = VoxelWorld(palette: [0, 0x64aa46, 0x8c6e46, 0xf0f0f0])
        ..addHeightmap(heights, size, maxHeight: 16, colors: colors)
        ..position.set(-32, -8, -32);
      final camera = PerspectiveCamera(50, 640 / 400, 0.1, 500)
        ..position.set(0, 45, 60)
        ..lookAt(0, 0, 0);

      // A crater where a ray from the camera meets the near left hill.
      world.updateMatrixWorld();
      final hit = world.pick(Ray(camera.position.clone(), Vector3(-18, 6, 18).sub(camera.position).normalize()))!;
      // ignore: avoid_print
      print('hit ${hit.x} ${hit.y} ${hit.z} value ${hit.value} normal ${hit.normal.toArray()}');
      final removed = world.removeSphere(Vector3(hit.x + 0.5, hit.y + 0.5, hit.z + 0.5), 7);
      // ignore: avoid_print
      print('removed ${removed.length}');
      world.update();

      final model = VOXLoader.buildMesh(VOXLoader().parse(vox.buffer)!.chunks[0])
        ..scale.setScalar(2)
        ..position.set(10, 10, 10);
      final scene = Scene()
        ..background = Color(0x88bbee)
        ..add(world)
        ..add(model)
        ..add(AmbientLight(0xffffff, 0.6))
        ..add(DirectionalLight(0xffffff, 2.5)..position.set(3, 5, 2));
      renderer.render(scene, camera);
      final image = renderer.texture!.asImage();
      final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      final file = File('${Directory.systemTemp.path}/voxels.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(png.buffer.asUint8List());
      renderer.dispose();
      return file.path;
    });

    // ignore: avoid_print
    print('frame: $path');
  });
}
