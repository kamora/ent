import 'dart:io';
import 'dart:ui' as ui;

import 'package:ent_renderer/ent_renderer.dart' show GpuRenderer;

/// Writes [renderer]'s last frame to the app's temporary directory as [name].png, on either renderer.
Future<void> save(GpuRenderer renderer, String name) async {
  final frame = renderer.frame!;
  final bytes = await frame.read();
  final descriptor = ui.ImageDescriptor.raw(
    await ui.ImmutableBuffer.fromUint8List(bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes)),
    width: frame.width,
    height: frame.height,
    pixelFormat: ui.PixelFormat.rgba8888,
  );
  final png = await (await (await descriptor.instantiateCodec()).getNextFrame()).image.toByteData(
    format: ui.ImageByteFormat.png,
  );
  File('${Directory.systemTemp.path}/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
}
