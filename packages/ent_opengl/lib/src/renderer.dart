// The renderer on OpenGL ES: ent_renderer's GpuRenderer drawing through a GLContext; an EntView shows its frames
// through a GLSurface.

import 'dart:async';

import 'package:ent_renderer/ent_renderer.dart';
import 'package:ent_renderer/gpu.dart' as gpu;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide Texture;
import 'package:flutter/widgets.dart' as widgets show Texture;

import 'backend.dart';

/// Renders an ent scene graph into an OpenGL ES texture, with the reference renderer's method names.
class OpenGLRenderer extends GpuRenderer {
  OpenGLRenderer._(
    super.context,
    super.library, {
    super.samples,
    super.loadKeepsColor,
    super.filtersFloat,
    super.readsDepth,
  });

  @override
  String get name => 'OpenGLRenderer';

  /// Loads the shader bundle (this package's asset, which its build hook writes with the `opengl_es` backend only) and
  /// creates a renderer on the process's [GLContext]. [antialias] is the reference renderer's constructor
  /// parameter: the frame is drawn with 4× MSAA and resolved.
  static Future<OpenGLRenderer> create({bool antialias = false}) async {
    final context = GLContext.shared;

    ByteData? bytes;
    Object? error;

    // An app reaches the bundle under this package's name; this package's own tests, where it is the root package,
    // without it.
    for (final key in const [
      'packages/ent_opengl/build/shaderbundles/ent.shaderbundle',
      'build/shaderbundles/ent.shaderbundle',
    ]) {
      try {
        bytes = await rootBundle.load(key);
        break;
      } catch (e) {
        error ??= e;
      }
    }

    if (bytes == null) {
      throw StateError('ent_opengl: no shader bundle; is the build hook of ent_opengl enabled? $error');
    }

    // The hook writes an empty bundle where this renderer is not drawn.
    if (bytes.lengthInBytes == 0) {
      throw StateError(
        'ent_opengl: not built for this platform: ent_opengl does not support it, or the "renderers" map of the '
        'app\'s shader registry gives it to another renderer.',
      );
    }

    final library = GLLibrary(bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes));

    // Outside a try: a shader missing from the bundle throws its own error, naming the shader.
    final passes = GpuPasses(context, library);
    return OpenGLRenderer._(
      context,
      library,
      samples: antialias ? 4 : 1,
      loadKeepsColor: await checkLoad(context),
      filtersFloat: await checkFloatFilter(context, passes),
      readsDepth: await checkDepthRead(context, passes),
    );
  }

  @override
  FrameDisplay createDisplay() => _SurfaceDisplay();
}

// Shows each frame in a GLSurface of the frame's size (made again when the size changes), as a Flutter texture at one
// frame pixel per physical pixel from the top left. At most two frames are in flight: show completes once the frame
// before this one is on screen, so EntView skips ticks rather than the CPU running ahead of the GPU.
final class _SurfaceDisplay implements FrameDisplay {
  GLSurface? _surface;

  bool _disposed = false;

  // The last frame presented, until it is on screen.
  Future<void>? _shown;

  @override
  Future<void> show(gpu.Texture frame) async {
    var surface = _surface;

    if (surface == null || surface.width != frame.width || surface.height != frame.height) {
      await surface?.dispose();
      surface = _surface = await GLSurface.create(GLContext.shared, frame.width, frame.height);
    }

    if (_disposed) {
      await surface.dispose();
      return;
    }

    final previous = _shown;
    _shown = surface.present(frame as GLTexture);
    await previous;
  }

  @override
  Widget build(double width, double height, double pixelRatio) {
    final surface = _surface;

    if (surface == null) {
      return SizedBox(width: width, height: height);
    }

    return SizedBox(
      width: width,
      height: height,
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: surface.width / pixelRatio,
          height: surface.height / pixelRatio,
          child: Builder(
            builder: (context) {
              return widgets.Texture(
                textureId: surface.textureId,
                // Unfiltered at one frame pixel per physical pixel; smoothed when a lower quality scales the frame up.
                filterQuality: pixelRatio < MediaQuery.devicePixelRatioOf(context)
                    ? FilterQuality.low
                    : FilterQuality.none,
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_surface?.dispose());
  }
}
