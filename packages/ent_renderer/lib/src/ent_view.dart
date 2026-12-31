// A widget that sizes a renderer to its layout and shows a frame per tick, through the renderer's FrameDisplay.

import 'dart:async';
import 'dart:ui' as ui show Color;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:ent/ent.dart';

import '../gpu.dart' as gpu;
import 'fast_cores.dart';
import 'gpu_renderer.dart';
import 'quality.dart';
import 'dynamic_resolution.dart';
import 'quality_round.dart';

/// How a renderer package shows the frames of its renderer in a widget tree ([GpuRenderer.createDisplay]).
abstract class FrameDisplay {
  /// Shows [frame], a texture the renderer drew. A display that shows it later returns a future; the view draws no
  /// other frame until it completes.
  FutureOr<void> show(gpu.Texture frame);

  /// The last frame shown from the top left of a box of [width] × [height] logical pixels, [pixelRatio] frame pixels
  /// per logical pixel: one per physical pixel at the device's pixel ratio, scaled up below it ([Quality.medium]).
  Widget build(double width, double height, double pixelRatio);

  /// Releases what the display holds.
  void dispose();
}

/// Called before each frame with the time since the view started, to animate the scene. As with a Flutter
/// [Ticker], the time keeps running while the view is paused, so a scene driven by it jumps ahead on resume.
typedef EntFrameCallback = void Function(Duration elapsed);

/// Called with a pointer event over the view and its position in normalized device coordinates, ready for
/// `Raycaster.setFromCamera`.
typedef EntPointerCallback = void Function(PointerEvent event, Vector2 ndc);

/// Renders [scene] through [camera] every frame. On resize it updates the renderer size and pixel ratio and, for a
/// PerspectiveCamera, the aspect ratio and projection, as the reference's examples do in their resize handler;
/// other cameras are left to the app. An empty layout renders nothing. The frame is shown at one image pixel per
/// physical pixel.
///
/// It does not render while muted by [TickerMode] (a covered route, an inactive tab) or while the app is paused or
/// hidden. The widget does not own [renderer]: it never disposes it, so one renderer can outlive or be shared by
/// views; the app disposes it.
///
/// The pointer callbacks give each event's position as normalized device coordinates ([ndc]), for picking with a
/// [Raycaster] as the reference's examples do; hover comes only from a mouse.
///
/// With a [composer], each frame is the composer's instead: its passes draw the scene (a `RenderPass` of [scene]
/// and [camera]) and their effects, such as bloom. The view sizes the composer with the renderer; the app owns and
/// disposes it.
///
/// With the renderer's [GpuRenderer.autoQuality] on, the view first runs a test round: real frames, [onFrame]
/// included, at [Quality.medium] and, if they come at 30 frames per second, at [Quality.high]. It sets the highest
/// level that fits, else [Quality.low], and calls [onQualityChosen]; until then [cover] hides the frames. The app keeps
/// what its [onFrame] does in the round from the player (sounds, for one) and starts play when the level is chosen.
class EntView extends StatefulWidget {
  /// A view that draws [scene] through [camera] with [renderer].
  const EntView({
    super.key,
    required this.renderer,
    required this.scene,
    required this.camera,
    this.composer,
    this.onFrame,
    this.onPointerDown,
    this.onPointerMove,
    this.onPointerUp,
    this.onPointerHover,
    this.cover,
    this.onQualityChosen,
  });

  /// The renderer that draws the frames; the app owns and disposes it.
  final GpuRenderer renderer;

  /// The scene drawn.
  final Object3D scene;

  /// The camera the scene is drawn through.
  final Camera camera;

  /// The post-processing chain that draws each frame in place of a plain render, or `null` for none.
  final EffectComposer? composer;

  /// Called before each frame.
  final EntFrameCallback? onFrame;

  /// Called when a pointer touches the view.
  final EntPointerCallback? onPointerDown;

  /// Called when a pointer that touches the view moves.
  final EntPointerCallback? onPointerMove;

  /// Called when a pointer stops touching the view.
  final EntPointerCallback? onPointerUp;

  /// Called when a mouse moves over the view without a button pressed.
  final EntPointerCallback? onPointerHover;

  /// What covers the view during the test round of [GpuRenderer.autoQuality], such as a loading screen; `null` covers
  /// it with black.
  final Widget? cover;

  /// Called with the quality the test round of [GpuRenderer.autoQuality] has set, before the first frame after it.
  final ValueChanged<Quality>? onQualityChosen;

  /// The normalized device coordinates of [local], a position in a view of [size], both in logical pixels as the
  /// reference uses CSS pixels: x from -1 at the left to 1 at the right, y from -1 at the bottom to 1 at the top.
  static Vector2 ndc(Offset local, Size size) {
    return Vector2(local.dx / size.width * 2 - 1, -local.dy / size.height * 2 + 1);
  }

  @override
  State<EntView> createState() => _EntViewState();
}

class _EntViewState extends State<EntView> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;

  late FrameDisplay _display;

  // Whether the display is still showing the last frame.
  bool _showing = false;

  Size _size = Size.zero;

  // The pixel ratio frames are drawn at: the device's, or less below Quality.high.
  double _drawn = 1;

  // The renderer whose test round the view has run or is running (with autoQuality on), and the round while it runs.
  GpuRenderer? _tested;

  QualityRound? _round;

  // Dynamic resolution, while the renderer's dynamicResolution is on.
  final DynamicResolution _scaler = DynamicResolution();

  // Whether the view holds its thread on the fast cores ([GpuRenderer.preferFastCores]).
  bool _fast = false;

  @override
  void initState() {
    super.initState();
    _display = widget.renderer.createDisplay();
    _ticker = createTicker(_tick)..start();
  }

  @override
  void didUpdateWidget(EntView old) {
    super.didUpdateWidget(old);

    // A new renderer, camera or composer is sized on the next layout; a new renderer brings its own display.
    if (widget.renderer != old.renderer || widget.camera != old.camera || widget.composer != old.composer) {
      _size = Size.zero;
    }

    if (widget.renderer != old.renderer) {
      _display.dispose();
      _display = widget.renderer.createDisplay();
    }
  }

  void _tick(Duration elapsed) {
    _cores();

    if (_size.isEmpty) {
      return;
    }

    if (_showing) {
      return;
    }

    if (!SchedulerBinding.instance.framesEnabled) {
      _round?.pause();
      return;
    }

    _test(elapsed);
    _scale(elapsed);
    widget.onFrame?.call(elapsed);
    final display = _display;
    final shown = display.show(_render());

    if (shown is! Future<void>) {
      setState(() {});
      return;
    }

    _showing = true;
    shown.whenComplete(() {
      _showing = false;

      if (mounted && display == _display) {
        setState(() {});
      }
    });
  }

  // Moves the renderer's render scale with the time between frames while its dynamicResolution is on and no test round
  // runs; the view sizes the frame anew on its next layout.
  void _scale(Duration elapsed) {
    final renderer = widget.renderer;

    if (!renderer.dynamicResolution) {
      _scaler.reset();
      return;
    }

    if (_round != null) {
      _scaler.reset();
      return;
    }

    final scale = _scaler.frame(elapsed, renderer.renderScale, renderer.lowestScale);

    if (scale != null) {
      renderer.renderScale = scale;
    }
  }

  // Holds or releases the fast cores as the renderer's preferFastCores asks, before the frame and the test round run.
  void _cores() {
    if (widget.renderer.preferFastCores == _fast) {
      return;
    }

    _fast = widget.renderer.preferFastCores;

    if (_fast) {
      FastCores.hold();
    } else {
      FastCores.release();
    }
  }

  // The frame: the composer's, whose last pass draws into the renderer's frame texture, or a plain render.
  gpu.Texture _render() {
    final composer = widget.composer;

    if (composer == null) {
      widget.renderer.render(widget.scene, widget.camera);
    } else {
      composer.render();
    }

    return widget.renderer.frame!;
  }

  void _resize(Size size, double pixelRatio) {
    if (size.isEmpty || size.isInfinite) {
      _size = Size.zero;
      return;
    }

    if (_fits(size, pixelRatio)) {
      return;
    }

    final renderer = widget.renderer;
    _size = size;
    renderer
      ..setPixelRatio(pixelRatio)
      ..setSize(size.width, size.height);
    _drawn = renderer.drawingPixelRatio;
    widget.composer
      ?..setPixelRatio(_drawn)
      ..setSize(size.width, size.height);
    final camera = widget.camera;

    if (camera is PerspectiveCamera) {
      camera.aspect = size.width / size.height;
      camera.updateProjectionMatrix();
    }
  }

  // Takes the frame starting at [elapsed] into the renderer's test round, starting the round at the first frame with
  // autoQuality on: the renderer draws it at the round's level, or at the chosen one once the round is over.
  void _test(Duration elapsed) {
    final renderer = widget.renderer;

    if (_tested != renderer) {
      if (!renderer.autoQuality) {
        return;
      }

      _tested = renderer;
      _round = QualityRound();
    }

    final round = _round;

    if (round == null) {
      return;
    }

    final chosen = round.frame(elapsed);

    if (chosen == null) {
      _set(round.level);
      return;
    }

    _round = null;
    _set(chosen);
    setState(() {});
    widget.onQualityChosen?.call(chosen);
  }

  // Sets the renderer's quality; the next layout sizes the view for its pixel ratio.
  void _set(Quality level) {
    if (widget.renderer.quality == level) {
      return;
    }

    widget.renderer.quality = level;
    setState(() {});
  }

  // Whether the cover hides the frames: while the test round runs, or until it starts.
  bool _covered() {
    if (_round != null) {
      return true;
    }

    if (_tested == widget.renderer) {
      return false;
    }

    return widget.renderer.autoQuality;
  }

  // Whether the renderer and composer are sized for [size] at [pixelRatio], with frames drawn at the ratio the
  // composer was given.
  bool _fits(Size size, double pixelRatio) {
    if (size != _size) {
      return false;
    }

    if (widget.renderer.getPixelRatio() != pixelRatio) {
      return false;
    }

    return widget.renderer.drawingPixelRatio == _drawn;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _display.dispose();

    if (_fast) {
      FastCores.release();
    }

    super.dispose();
  }

  // Wraps [callback] to pass the event's NDC in the current layout; none while the view is empty.
  void Function(T)? _pointer<T extends PointerEvent>(EntPointerCallback? callback) {
    if (callback == null) {
      return null;
    }

    return (event) {
      if (!_size.isEmpty) {
        callback(event, EntView.ndc(event.localPosition, _size));
      }
    };
  }

  @override
  Widget build(BuildContext context) {
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);
    return Listener(
      onPointerDown: _pointer(widget.onPointerDown),
      onPointerMove: _pointer(widget.onPointerMove),
      onPointerUp: _pointer(widget.onPointerUp),
      onPointerHover: _pointer(widget.onPointerHover),
      child: LayoutBuilder(
        builder: (context, constraints) {
          _resize(constraints.biggest, pixelRatio);
          return Stack(
            alignment: Alignment.topLeft,
            children: [
              _display.build(constraints.maxWidth, constraints.maxHeight, _drawn),
              if (_covered()) Positioned.fill(child: widget.cover ?? const ColoredBox(color: ui.Color(0xFF000000))),
            ],
          );
        },
      ),
    );
  }
}
