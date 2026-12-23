// Shadow maps for directional and spot lights. The reference renderer draws the casters into a depth texture and
// samples it with a comparison sampler (PCFShadowMap) or nearest filtering (BasicShadowMap); Flutter GPU has
// neither comparison samplers nor a sampleable depth format here, so each map is a float color target holding the
// fragment's depth (MeshDepthMaterial with packing 0, shaders/depth.glsl), drawn with a depth buffer, and
// shaders/lights.glsl filters the comparisons itself. A VSMShadowMap blurs that depth (shaders/vsm.frag) into two
// more targets, [ShadowTarget.pass] and [ShadowTarget.map] (the reference's `shadow.mapPass` and `shadow.map`), RGBA
// half floats where the reference's are RG ones. The receivers read every light's map from one [ShadowAtlas].

import 'dart:math' as math;

import 'package:ent_renderer/gpu.dart' as gpu;
import 'package:ent/ent.dart';
import 'package:vector_math/vector_math.dart' as vm;

/// The renderer's shadow settings, `renderer.shadowMap` in the reference (its shadow map's public properties).
class ShadowMap {
  /// Whether lights with `castShadow` render shadow maps and lit materials receive them.
  bool enabled = false;

  /// Whether the maps are rendered every frame; otherwise only when [needsUpdate] is set.
  bool autoUpdate = true;

  /// Renders the maps once in the next frame while [autoUpdate] is off; reset after that frame.
  bool needsUpdate = false;

  /// [BasicShadowMap], [PCFShadowMap] (the default) or [VSMShadowMap] (directional and spot lights; point lights
  /// cast none, with the reference's warning); [PCFSoftShadowMap] falls back to PCF with a warning, as there.
  int type = PCFShadowMap;
}

/// Switches [shadow]'s camera to Impeller's depth range, the WebGPU coordinate system, and updates its projection, as
/// the reference does when a map is [created] (and here also the first time a SpotLight.map projects through it);
/// SpotLightShadow.updateMatrices then rebuilds it in that system when the light's angle, the map's aspect or the
/// distance change. LightShadow's shadow matrix keeps z for this system instead of mapping [−1, 1] to [0, 1], so the
/// depth a map stores and the depth compared with it are both z / w here, as both are 0.5 × z / w + 0.5 in the
/// reference: the same value, rounded differently.
void prepareShadow(LightShadow shadow, {bool created = false}) {
  final camera = shadow.camera;

  if (camera.coordinateSystem == GPUCoordinateSystem && !created) {
    return;
  }

  camera.coordinateSystem = GPUCoordinateSystem;

  if (camera is PerspectiveCamera) {
    camera.updateProjectionMatrix();
  } else if (camera is OrthographicCamera) {
    camera.updateProjectionMatrix();
  }
}

/// One light's shadow map: the depth per texel in [texture], cleared to 1 (the far plane), and the depth buffer
/// it is drawn with; for VSM ([vsm]) also the blur's targets.
class ShadowTarget {
  ShadowTarget(gpu.GpuContext context, this.width, this.height, {bool vsm = false})
    : pass = vsm ? _half(context, width, height) : null,
      map = vsm ? _half(context, width, height) : null,
      texture = context.createTexture(gpu.StorageMode.devicePrivate, width, height, format: gpu.PixelFormat.r32Float),
      _depth = context.createTexture(
        gpu.StorageMode.deviceTransient,
        width,
        height,
        format: context.defaultDepthStencilFormat,
        enableShaderReadUsage: false,
      );

  final int width;

  final int height;

  final gpu.Texture texture;

  final gpu.Texture _depth;

  /// The vertical blur's mean and standard deviation in rg (the reference's `shadow.mapPass`), VSM only.
  final gpu.Texture? pass;

  /// The blurred mean and standard deviation the receivers sample (the reference's `shadow.map`), VSM only.
  final gpu.Texture? map;

  /// The blur's targets: RGBA half floats (Flutter GPU has no RG half-float format).
  static gpu.Texture _half(gpu.GpuContext context, int width, int height) {
    return context.createTexture(
      gpu.StorageMode.devicePrivate,
      width,
      height,
      format: gpu.PixelFormat.r16g16b16a16Float,
      enableRenderTargetUsage: true,
      enableShaderReadUsage: true,
    );
  }

  /// The depth texture's sampling (the reference: NearestFilter for BasicShadowMap; PCF's LinearFilter is applied by
  /// the shader over nearest reads), clamped to the edge.
  static final gpu.SamplerOptions sampler = gpu.SamplerOptions();

  /// LinearFilter, clamped to the edge: the VSM blur targets.
  static final gpu.SamplerOptions linear = gpu.SamplerOptions(
    minFilter: gpu.MinMagFilter.linear,
    magFilter: gpu.MinMagFilter.linear,
  );

  gpu.RenderTarget attachments() {
    return gpu.RenderTarget.singleColor(
      gpu.ColorAttachment(texture: texture, clearValue: vm.Vector4(1, 1, 1, 1)),
      depthStencilAttachment: gpu.DepthStencilAttachment(texture: _depth, depthClearValue: 1),
    );
  }
}

/// Every shadow map of a frame in one texture, each light's in its own region, so the shaders read them all through
/// one sampler (shaders/lights.glsl): with a sampler per map, every read chose among them at run time, a branch the
/// Galaxy S10's Mali-G76 paid for at each of the 50 reads in the physical program (236 ms a frame in the voxels demo,
/// 105 ms with one sampler). The maps keep their own targets and are copied in after the shadow pass, so a light
/// that does not update keeps its map. The regions are counted in rows of memory, as the shaders count them.
class ShadowAtlas {
  ShadowAtlas(this._context);

  /// The atlas's largest side, a limit chosen, not measured: phones' GPUs take textures at least this wide.
  static const int maxSize = 8192;

  final gpu.GpuContext _context;

  /// The atlas: depth in r, or for VSMShadowMap ([vsm]) the blurred mean and standard deviation in rg.
  gpu.Texture? texture;

  bool vsm = false;

  final Map<LightShadow, List<double>> _regions = {};

  /// [shadow]'s map in the atlas: its width and height, then its first texel; `null` when it has none.
  List<double>? regionOf(LightShadow shadow) => _regions[shadow];

  /// Places [maps] (each a light's shadow and its map's width and height), makes the atlas texture to hold them, and
  /// returns each one's first texel, or `null` for one that does not fit.
  List<(int, int)?> place(List<(LightShadow, int, int)> maps, {required bool vsm}) {
    final (width, height, origins) = pack([for (final (_, w, h) in maps) (w, h)]);
    final format = vsm ? gpu.PixelFormat.r16g16b16a16Float : gpu.PixelFormat.r32Float;
    final old = texture;
    _regions.clear();

    if (old == null || old.width != width || old.height != height || this.vsm != vsm) {
      texture = _context.createTexture(
        gpu.StorageMode.devicePrivate,
        width,
        height,
        format: format,
        enableRenderTargetUsage: true,
        enableShaderReadUsage: true,
      );
      this.vsm = vsm;
    }

    for (var i = 0; i < maps.length; i++) {
      final (shadow, w, h) = maps[i];
      final origin = origins[i];

      if (origin == null) {
        continue;
      }

      _regions[shadow] = [w.toDouble(), h.toDouble(), origin.$1.toDouble(), origin.$2.toDouble()];
    }

    return origins;
  }

  /// The atlas's width and height for [sizes] and each one's first texel (`null` where it does not fit): rows of
  /// maps, the tallest first, as wide as the widest map, twice as wide while the rows would pass [maxSize].
  static (int, int, List<(int, int)?>) pack(List<(int, int)> sizes) {
    final order = [for (var i = 0; i < sizes.length; i++) i]
      ..sort((a, b) {
        final c = sizes[b].$2 - sizes[a].$2;
        if (c != 0) {
          return c;
        }

        return a - b;
      });
    var width = math.min(sizes.fold(1, (w, s) => math.max(w, s.$1)), maxSize);

    while (true) {
      final origins = List<(int, int)?>.filled(sizes.length, null);
      var height = 1;
      var x = 0;
      var y = 0;
      var row = 0;

      for (final i in order) {
        final (w, h) = sizes[i];

        if (x + w > width) {
          y += row;
          x = 0;
          row = 0;
        }

        if (w > width || y + h > maxSize) {
          continue;
        }

        origins[i] = (x, y);
        x += w;
        row = math.max(row, h);
        height = math.max(height, y + h);
      }

      if (!origins.contains(null) || width >= maxSize) {
        return (width, height, origins);
      }

      width = math.min(width * 2, maxSize);
    }
  }
}
