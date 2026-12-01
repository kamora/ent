import 'package:ent_flutter/ent_flutter.dart';
import 'package:flutter/services.dart' show PhysicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a red cube drawn with the hosted ent_flutter', (tester) async {
    final messages = <String>[];
    setConsoleFunction((type, message, params) => messages.add(message));
    final pixel = await tester.runAsync(() async {
      final renderer = await FlutterGpuRenderer.create();
      renderer.setSize(32, 32);
      final scene = Scene()..add(Mesh(BoxGeometry(1, 1, 1), MeshBasicMaterial({'color': 0xff0000})));
      scene.add(Mesh(BoxGeometry(1, 1, 1), MeshBasicMaterial({'wireframe': true})));
      final camera = PerspectiveCamera(50, 1, 0.1, 10)..position.z = 2;
      renderer.render(scene, camera);
      final image = renderer.texture!.asImage();
      final bytes = (await image.toByteData())!;
      renderer.dispose();
      return [for (var i = 0; i < 4; i++) bytes.getUint8((16 * 32 + 16) * 4 + i)];
    });
    expect(pixel, [255, 0, 0, 255]);
    expect(Game(Scene()).time, 0, reason: 'the game layer comes with the renderer package');
    expect(keyCode(PhysicalKeyboardKey.keyW), 'KeyW', reason: 'so do the input widgets');
    expect(messages, contains(startsWith('ENT.FlutterGpuRenderer: wireframe')));
  });
}
