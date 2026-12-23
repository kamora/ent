---
title: Quickstart
description: A new Flutter app that draws a lit, turning cube with Ent Engine, in five steps.
---

# Quickstart

A new Flutter app that draws a lit, turning cube with Ent Engine on macOS. You need Flutter 3.47.6 or later and a Mac;
nothing else. The same app runs on iOS, and on Android with the OpenGL ES renderer (see the last section).

## 1. Create the app and add Ent

<!-- check: run -->
```sh
flutter create --platforms macos hello_ent
cd hello_ent
flutter pub add ent_flutter
```

`ent_flutter` is the Flutter GPU renderer, and it exports all of the engine, so it is the only Ent package the app
needs.

## 2. Turn on Flutter GPU

Ent draws with Flutter GPU, a preview feature of Flutter that is off by default. On macOS, set two keys in
`macos/Runner/Info.plist`:

<!-- check: run -->
```sh
/usr/libexec/PlistBuddy -c "Add :FLTEnableFlutterGPU bool true" macos/Runner/Info.plist
/usr/libexec/PlistBuddy -c "Add :FLTEnableImpeller bool true" macos/Runner/Info.plist
```

Without them, `FlutterGpuRenderer.create()` throws a `StateError` that names the switch.

## 3. List the shaders the app draws with

Ent compiles no shader while the app runs: each material setup is a shader variant, built with the app. Name the
variants in a file next to `pubspec.yaml`. The cube's `MeshStandardMaterial`, with no maps, is the variant `physical`:

<!-- check: file ent_shaders.json -->
```json
{
	"variants": [
		"physical"
	]
}
```

Then point the renderer's build hook at the file, at the end of `pubspec.yaml`:

<!-- check: append pubspec.yaml -->
```yaml
hooks:
  user_defines:
    ent_flutter:
      shaders: ent_shaders.json
```

A draw whose variant is missing throws a `StateError` that names its key, so an app learns its list by running.

## 4. Write the scene

Replace `lib/main.dart`:

<!-- check: file lib/main.dart -->
```dart
import 'package:ent_flutter/ent_flutter.dart';
import 'package:flutter/widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterPlatform.install();
  final renderer = await FlutterGpuRenderer.create();

  final camera = PerspectiveCamera(60, 1, 0.1, 100)..position.set(0, 1.5, 4);
  camera.lookAt(Vector3(0, 0, 0));

  final cube = Mesh(BoxGeometry(1, 1, 1), MeshStandardMaterial({'color': 0x44aa88, 'roughness': 0.4}));
  final scene = Scene()
    ..background = Color(0x202020)
    ..add(cube)
    ..add(AmbientLight(0xffffff, 0.3))
    ..add(DirectionalLight(0xffffff, 2)..position.set(3, 5, 2));

  runApp(
    EntView(
      renderer: renderer,
      scene: scene,
      camera: camera,
      onFrame: (elapsed) => cube.rotation.y = elapsed.inMicroseconds / 1e6,
    ),
  );
}
```

`FlutterPlatform.install()` gives the engine Flutter's image and file loading. `EntView` draws the scene every frame
at the screen's pixel ratio and keeps the camera's aspect in step with its size; `onFrame` turns the cube with the
time since the view started.

The default test `flutter create` wrote refers to the counter app that is gone now, so remove it:

<!-- check: run -->
```sh
rm test/widget_test.dart
```

## 5. Run it

```sh
flutter run -d macos
```

## Where to go next

- iOS: add `ios` to the app's platforms and set the same two keys in `ios/Runner/Info.plist`.
- Android: Flutter GPU draws only where Impeller runs on Vulkan. Many phones fall back to OpenGL ES, so use
  `ent_opengl`, the OpenGL ES renderer, with the same scene code (`docs/opengl.md`).
- Picking, orbit controls and glTF models: `examples/worm/lib/getting_started.dart` and `docs/usage.md`.
