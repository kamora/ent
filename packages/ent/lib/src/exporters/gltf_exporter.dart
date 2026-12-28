part of '../../ent.dart';

/// The `KHR_mesh_quantization` extension allows these extra attribute component types.
const Map<String, List<String>> _gltfExporterQuantizationTypes = {
  'POSITION': [
    'byte',
    'byte normalized',
    'unsigned byte',
    'unsigned byte normalized',
    'short',
    'short normalized',
    'unsigned short',
    'unsigned short normalized',
  ],
  'NORMAL': ['byte normalized', 'short normalized'],
  'TANGENT': ['byte normalized', 'short normalized'],
  'TEXCOORD': ['byte', 'byte normalized', 'unsigned byte', 'short', 'short normalized', 'unsigned short'],
};

/// Creates the writer's plugin for one export: the reference's plugin callback.
typedef GLTFExporterPluginCallback = GLTFExporterPlugin Function(GLTFWriter writer);

/// A plugin of the [GLTFExporter]: the reference's duck-typed extension object, whose methods are all optional; here
/// each does nothing unless a plugin overrides it (exception E-GLTF).
abstract class GLTFExporterPlugin {
  /// The plugin's name, the glTF extension it writes.
  String get name;

  /// Called with the objects to export before anything is written.
  void beforeParse(List<Object3D> input) {}

  /// Called with the objects that were exported, after everything is written.
  void afterParse(List<Object3D> input) {}

  /// Adds to the definition of the node written for [object].
  void writeNode(Object3D object, Map<String, Object?> nodeDef) {}

  /// Adds to the definition of the mesh written for [mesh].
  void writeMesh(Object3D mesh, Map<String, Object?> meshDef) {}

  /// Adds to the definition of the material written for [material].
  Future<void> writeMaterialAsync(Material material, Map<String, Object?> materialDef) async {}

  /// Adds to the definition of the texture written for [map].
  Future<void> writeTexture(Texture map, Map<String, Object?> textureDef) async {}
}

/// An exporter for `glTF` 2.0.
///
/// glTF (GL Transmission Format) is an [open format specification](https://github.com/KhronosGroup/glTF/tree/master/specification/2.0)
/// for efficient delivery and loading of 3D content. Assets may be provided either in JSON (.gltf) or binary (.glb)
/// format. External files store textures (.jpg, .png) and additional binary data (.bin). A glTF asset may deliver one
/// or more scenes, including meshes, materials, textures, skins, skeletons, morph targets, animations, lights, and/or
/// cameras.
///
/// GLTFExporter supports the [glTF 2.0 extensions](https://github.com/KhronosGroup/glTF/tree/master/extensions/):
///
/// - KHR_lights_punctual
/// - KHR_materials_clearcoat
/// - KHR_materials_dispersion
/// - KHR_materials_emissive_strength
/// - KHR_materials_ior
/// - KHR_materials_iridescence
/// - KHR_materials_specular
/// - KHR_materials_sheen
/// - KHR_materials_transmission
/// - KHR_materials_unlit
/// - KHR_materials_volume
/// - KHR_mesh_quantization
/// - KHR_texture_transform
/// - EXT_materials_bump
/// - EXT_mesh_gpu_instancing
/// - EXT_texture_webp
///
/// ```dart
/// final exporter = GLTFExporter();
/// final data = await exporter.parseAsync(scene, options);
/// ```
class GLTFExporter {
  /// Constructs a new glTF exporter.
  GLTFExporter() {
    register((writer) => _GLTFExporterLightExtension(writer));
    register((writer) => _GLTFExporterMaterialsUnlitExtension(writer));
    register((writer) => _GLTFExporterMaterialsTransmissionExtension(writer));
    register((writer) => _GLTFExporterMaterialsVolumeExtension(writer));
    register((writer) => _GLTFExporterMaterialsIorExtension(writer));
    register((writer) => _GLTFExporterMaterialsSpecularExtension(writer));
    register((writer) => _GLTFExporterMaterialsClearcoatExtension(writer));
    register((writer) => _GLTFExporterMaterialsDispersionExtension(writer));
    register((writer) => _GLTFExporterMaterialsIridescenceExtension(writer));
    register((writer) => _GLTFExporterMaterialsSheenExtension(writer));
    register((writer) => _GLTFExporterMaterialsAnisotropyExtension(writer));
    register((writer) => _GLTFExporterMaterialsEmissiveStrengthExtension(writer));
    register((writer) => _GLTFExporterMaterialsBumpExtension(writer));
    register((writer) => _GLTFExporterMeshGpuInstancing(writer));
  }

  /// A reference to a texture utils module, which turns compressed textures into readable ones.
  GLTFExporterTextureUtils? textureUtils;

  /// The callbacks making the plugins of each export.
  final List<GLTFExporterPluginCallback> pluginCallbacks = [];

  /// Registers a plugin callback. This API is internally used to implement the various glTF extensions but can also
  /// used by third-party code to add additional logic to the exporter.
  GLTFExporter register(GLTFExporterPluginCallback callback) {
    if (!pluginCallbacks.contains(callback)) {
      pluginCallbacks.add(callback);
    }

    return this;
  }

  /// Unregisters a plugin callback.
  GLTFExporter unregister(GLTFExporterPluginCallback callback) {
    pluginCallbacks.remove(callback);
    return this;
  }

  /// Sets the texture utils for this exporter. Only relevant when compressed textures have to be exported.
  GLTFExporter setTextureUtils(GLTFExporterTextureUtils? utils) {
    textureUtils = utils;
    return this;
  }

  /// Parses the given scenes and generates the glTF output.
  ///
  /// [input] is an [Object3D] (a [Scene]) or a list of them. [onDone] receives the glTF JSON as a map, or for the
  /// `binary` option the GLB as a [ByteBuffer]. The [options] are:
  ///
  /// - `binary` (default `false`): export in binary (.glb) format, returning a [ByteBuffer].
  /// - `trs` (default `false`): export position, rotation and scale instead of a matrix per node.
  /// - `onlyVisible` (default `true`): export only visible objects.
  /// - `maxTextureSize` (default infinity): restrict image maximum size (both width and height) to the given value.
  /// - `animations` (default none): the list of [AnimationClip]s to include, or for several inputs a list of such
  ///   lists, one per input.
  /// - `includeCustomExtensions` (default `false`): export custom glTF extensions defined in an object's
  ///   `userData['gltfExtensions']`.
  /// - `copyright` (default none): the copyright written into the asset.
  void parse(
    Object input,
    void Function(Object result) onDone,
    void Function(Object error) onError, [
    Map<String, Object?> options = const {},
  ]) {
    final writer = GLTFWriter();
    final plugins = <GLTFExporterPlugin>[];

    for (var i = 0, il = pluginCallbacks.length; i < il; i++) {
      plugins.add(pluginCallbacks[i](writer));
    }

    writer.setPlugins(plugins);
    writer.setTextureUtils(textureUtils);
    writer.writeAsync(input, onDone, options).catchError((Object e) => onError(e));
  }

  /// Async version of [parse].
  Future<Object> parseAsync(Object input, [Map<String, Object?> options = const {}]) {
    final completer = Completer<Object>();
    parse(input, completer.complete, completer.completeError, options);
    return completer.future;
  }
}

/// What turns compressed textures into readable ones for the [GLTFExporter], which cannot read their data: the
/// reference's `WebGLTextureUtils` or `WebGPUTextureUtils`, supplied by a renderer.
abstract interface class GLTFExporterTextureUtils {
  /// A readable copy of [texture], at most [maxTextureSize] pixels wide and high.
  Future<Texture> decompress(Texture texture, [double maxTextureSize = double.infinity]);
}

// Constants

abstract final class _GLTFExporterConstants {
  static const POINTS = 0x0000;
  static const LINES = 0x0001;
  static const LINE_LOOP = 0x0002;
  static const LINE_STRIP = 0x0003;
  static const TRIANGLES = 0x0004;

  static const BYTE = 0x1400;
  static const UNSIGNED_BYTE = 0x1401;
  static const SHORT = 0x1402;
  static const UNSIGNED_SHORT = 0x1403;
  static const INT = 0x1404;
  static const UNSIGNED_INT = 0x1405;
  static const FLOAT = 0x1406;

  static const ARRAY_BUFFER = 0x8892;
  static const ELEMENT_ARRAY_BUFFER = 0x8893;

  static const NEAREST = 0x2600;
  static const LINEAR = 0x2601;
  static const NEAREST_MIPMAP_NEAREST = 0x2700;
  static const LINEAR_MIPMAP_NEAREST = 0x2701;
  static const NEAREST_MIPMAP_LINEAR = 0x2702;
  static const LINEAR_MIPMAP_LINEAR = 0x2703;

  static const CLAMP_TO_EDGE = 33071;
  static const MIRRORED_REPEAT = 33648;
  static const REPEAT = 10497;
}

const _gltfExporterQuantization = 'KHR_mesh_quantization';

const Map<int, int> _gltfExporterToGL = {
  NearestFilter: _GLTFExporterConstants.NEAREST,
  NearestMipmapNearestFilter: _GLTFExporterConstants.NEAREST_MIPMAP_NEAREST,
  NearestMipmapLinearFilter: _GLTFExporterConstants.NEAREST_MIPMAP_LINEAR,
  LinearFilter: _GLTFExporterConstants.LINEAR,
  LinearMipmapNearestFilter: _GLTFExporterConstants.LINEAR_MIPMAP_NEAREST,
  LinearMipmapLinearFilter: _GLTFExporterConstants.LINEAR_MIPMAP_LINEAR,
  ClampToEdgeWrapping: _GLTFExporterConstants.CLAMP_TO_EDGE,
  RepeatWrapping: _GLTFExporterConstants.REPEAT,
  MirroredRepeatWrapping: _GLTFExporterConstants.MIRRORED_REPEAT,
};

const Map<String, String> _gltfExporterPathProperties = {
  'scale': 'scale',
  'position': 'translation',
  'quaternion': 'rotation',
  'morphTargetInfluences': 'weights',
};

final _gltfExporterDefaultSpecularColor = Color();

// GLB constants
// https://github.com/KhronosGroup/glTF/blob/master/specification/2.0/README.md#glb-file-format-specification

const _gltfExporterGlbHeaderBytes = 12;
const _gltfExporterGlbHeaderMagic = 0x46546C67;
const _gltfExporterGlbVersion = 2;

const _gltfExporterGlbChunkPrefixBytes = 8;
const _gltfExporterGlbChunkTypeJson = 0x4E4F534A;
const _gltfExporterGlbChunkTypeBin = 0x004E4942;

// Utility functions

/// Whether both lists hold the same numbers, in order.
bool _gltfExporterEqualArray(List<Object?> array1, List<Object?> array2) {
  if (array1.length != array2.length) {
    return false;
  }

  for (var i = 0; i < array1.length; i++) {
    if (array1[i] != array2[i]) {
      return false;
    }
  }

  return true;
}

/// Whether [matrix] is the identity.
bool _gltfExporterIsIdentityMatrix(Matrix4 matrix) {
  return _gltfExporterEqualArray(matrix.elements, const [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);
}

/// The value of component [a] of item [i] of [attribute], as an accessor stores it: normalized integer data back in
/// its integer range.
double _gltfExporterComponent(BufferAttributeLike attribute, int i, int a) {
  // no support for interleaved data for itemSize > 4
  if (attribute.itemSize > 4) {
    return attribute.array[i * attribute.itemSize + a].toDouble();
  }

  final value = switch (a) {
    0 => attribute.getX(i),
    1 => attribute.getY(i),
    2 => attribute.getZ(i),
    _ => attribute.getW(i),
  };

  if (attribute.normalized) {
    return MathUtils.normalize(value, attribute.array);
  }

  return value;
}

/// The min and max of the items of [attribute] from [start] to `start + count`, as lists of `itemSize` components.
({List<double> min, List<double> max}) _gltfExporterGetMinMax(BufferAttributeLike attribute, int start, int count) {
  final output = (
    min: List<double>.filled(attribute.itemSize, double.infinity),
    max: List<double>.filled(attribute.itemSize, double.negativeInfinity),
  );

  for (var i = start; i < start + count; i++) {
    for (var a = 0; a < attribute.itemSize; a++) {
      final value = _gltfExporterComponent(attribute, i, a);
      output.min[a] = math.min(output.min[a], value);
      output.max[a] = math.max(output.max[a], value);
    }
  }

  return output;
}

/// The required size and padding for a buffer, rounded to the next 4-byte boundary.
/// https://github.com/KhronosGroup/glTF/tree/master/specification/2.0#data-alignment
int _gltfExporterGetPaddedBufferSize(int bufferSize) {
  return (bufferSize / 4).ceil() * 4;
}

/// [bytes] aligned to a 4-byte boundary: themselves when they are, else a copy filled with [paddingByte].
Uint8List _gltfExporterGetPaddedArrayBuffer(Uint8List bytes, [int paddingByte = 0]) {
  final paddedLength = _gltfExporterGetPaddedBufferSize(bytes.length);

  if (paddedLength == bytes.length) {
    return bytes;
  }

  final array = Uint8List(paddedLength)..setAll(0, bytes);

  if (paddingByte != 0) {
    array.fillRange(bytes.length, paddedLength, paddingByte);
  }

  return array;
}

/// The size of an image the exporter draws: a [DataImage]'s, or a platform image's from [ImageUtils.platform]; 0 × 0
/// for `null`.
({int width, int height}) _gltfExporterImageSize(Object? image) {
  if (image == null) {
    return (width: 0, height: 0);
  }

  if (image is DataImage) {
    return (width: image.width ?? 0, height: image.height ?? 0);
  }

  final size = ImageUtils.platform?.getSize(image);

  if (size == null) {
    throw EntError('ENT.GLTFExporter: Invalid image type. Unable to read the size of $image.');
  }

  return (width: size.width, height: size.height);
}

/// [value] stored into a `Uint8ClampedArray`: clamped to [0, 255] and rounded half to even.
int _gltfExporterClamped(double value) {
  if (value.isNaN) {
    return 0;
  }

  final clamped = value.clamp(0.0, 255.0);
  final floor = clamped.floorToDouble();
  final fraction = clamped - floor;

  if (fraction > 0.5) {
    return floor.toInt() + 1;
  }

  if (fraction < 0.5) {
    return floor.toInt();
  }

  return floor.toInt().isEven ? floor.toInt() : floor.toInt() + 1;
}

/// The canvas operations, which a platform package supplies.
ImageCanvas _gltfExporterCanvas() {
  final canvas = ImageUtils.canvas;

  if (canvas == null) {
    throw StateError('ENT.GLTFExporter: exporting textures needs an ImageCanvas (ImageUtils.canvas).');
  }

  return canvas;
}

/// [image] drawn into a [width] × [height] canvas, as straight RGBA bytes, top row first: a [DataImage]'s data as it
/// is when the sizes match, anything else through the canvas platform.
Uint8List _gltfExporterDrawImage(Object image, int width, int height) {
  if (image is DataImage) {
    final size = _gltfExporterImageSize(image);
    final source = _gltfExporterCanvas().createImage(
      size.width,
      size.height,
      Uint8List.fromList([for (final value in image.data! as List<num>) value.toInt().clamp(0, 255)]),
    );
    return _gltfExporterCanvas().getImageData(source, width, height);
  }

  return _gltfExporterCanvas().getImageData(image, width, height);
}

/// The caches of one export.
class _GLTFWriterCache {
  final meshes = <String, int?>{};
  final attributes = <Object, int?>{};
  final attributesNormalized = <BufferAttributeLike, BufferAttributeLike>{};
  final materials = <String, int?>{};
  final textures = <Texture, int>{};
  final images = <Object, Map<String, int>>{};
  final normalMaps = <Texture, Map<String, Texture>>{};
}

/// One export of the [GLTFExporter]: the glTF JSON and the buffers it is building. Plugins write through it.
class GLTFWriter {
  /// The plugins of this export.
  List<GLTFExporterPlugin> plugins = [];

  /// The export's options, with the defaults filled in.
  Map<String, Object?> options = {};

  /// Work that completes before the output is put together: images being encoded.
  final List<Future<void>> pending = [];

  /// The binary data of the single buffer, in order.
  final List<Uint8List> buffers = [];

  /// The length of [buffers] so far.
  int byteOffset = 0;

  /// The node each exported object became.
  final Map<Object3D, int> nodeMap = {};

  /// The skinned meshes, whose skins are written once every node is.
  final List<SkinnedMesh> skins = [];

  /// The names of the extensions the output uses.
  final Map<String, bool> extensionsUsed = {};

  /// The names of the extensions the output requires.
  final Map<String, bool> extensionsRequired = {};

  final Map<BufferAttributeLike, Map<bool, int>> _uids = {};
  var _uid = 0;

  /// The glTF JSON being written.
  final Map<String, Object?> json = {
    'asset': <String, Object?>{'version': '2.0', 'generator': 'ENT.GLTFExporter r$REVISION'},
  };

  final _cache = _GLTFWriterCache();

  /// The texture utils, for compressed textures.
  GLTFExporterTextureUtils? textureUtils;

  void setPlugins(List<GLTFExporterPlugin> plugins) {
    this.plugins = plugins;
  }

  void setTextureUtils(GLTFExporterTextureUtils? utils) {
    textureUtils = utils;
  }

  // The list [key] of the JSON, made on first use.
  List<Object?> _list(String key) => (json[key] ??= <Object?>[]) as List<Object?>;

  /// Parses scenes and generates the glTF output, given to [onDone]: see [GLTFExporter.parse] for [input] and
  /// [options].
  Future<void> writeAsync(
    Object input,
    void Function(Object result) onDone, [
    Map<String, Object?> options = const {},
  ]) async {
    this.options = {
      // default options
      'binary': false,
      'trs': false,
      'onlyVisible': true,
      'maxTextureSize': double.infinity,
      'animations': <Object?>[],
      'includeCustomExtensions': false,
      'copyright': null,
      ...options,
    };

    if ((this.options['animations']! as List).isNotEmpty) {
      // Only TRS properties, and not matrices, may be targeted by animation.
      this.options['trs'] = true;
    }

    await processInputAsync(input);
    await Future.wait(pending);

    // Merge buffers.
    final blob = BytesBuilder(copy: false);

    for (final buffer in buffers) {
      blob.add(buffer);
    }

    final merged = blob.takeBytes();

    // Declare extensions.
    final extensionsUsedList = extensionsUsed.keys.toList();
    final extensionsRequiredList = extensionsRequired.keys.toList();

    if (extensionsUsedList.isNotEmpty) {
      json['extensionsUsed'] = extensionsUsedList;
    }

    if (extensionsRequiredList.isNotEmpty) {
      json['extensionsRequired'] = extensionsRequiredList;
    }

    final jsonBuffers = json['buffers'] as List<Object?>?;

    // Update bytelength of the single buffer.
    if (jsonBuffers != null && jsonBuffers.isNotEmpty) {
      (jsonBuffers[0]! as Map<String, Object?>)['byteLength'] = merged.length;
    }

    final copyright = this.options['copyright'];

    if (copyright != null && copyright != '') {
      (json['asset']! as Map<String, Object?>)['copyright'] = copyright;
    }

    if (this.options['binary'] == true) {
      // https://github.com/KhronosGroup/glTF/blob/master/specification/2.0/README.md#glb-file-format-specification

      // Binary chunk.
      final binaryChunk = _gltfExporterGetPaddedArrayBuffer(merged);
      final binaryChunkPrefix = ByteData(_gltfExporterGlbChunkPrefixBytes)
        ..setUint32(0, binaryChunk.length, Endian.little)
        ..setUint32(4, _gltfExporterGlbChunkTypeBin, Endian.little);

      // JSON chunk. JSON writes a number that is not finite as null.
      final jsonChunk = _gltfExporterGetPaddedArrayBuffer(
        Uint8List.fromList(utf8.encode(jsonEncode(_object3dJsonCopy(json)))),
        0x20,
      );
      final jsonChunkPrefix = ByteData(_gltfExporterGlbChunkPrefixBytes)
        ..setUint32(0, jsonChunk.length, Endian.little)
        ..setUint32(4, _gltfExporterGlbChunkTypeJson, Endian.little);

      // GLB header.
      final totalByteLength =
          _gltfExporterGlbHeaderBytes +
          jsonChunkPrefix.lengthInBytes +
          jsonChunk.length +
          binaryChunkPrefix.lengthInBytes +
          binaryChunk.length;
      final header = ByteData(_gltfExporterGlbHeaderBytes)
        ..setUint32(0, _gltfExporterGlbHeaderMagic, Endian.little)
        ..setUint32(4, _gltfExporterGlbVersion, Endian.little)
        ..setUint32(8, totalByteLength, Endian.little);

      final glb = BytesBuilder(copy: false)
        ..add(header.buffer.asUint8List())
        ..add(jsonChunkPrefix.buffer.asUint8List())
        ..add(jsonChunk)
        ..add(binaryChunkPrefix.buffer.asUint8List())
        ..add(binaryChunk);
      onDone(glb.takeBytes().buffer);
    } else {
      if (jsonBuffers != null && jsonBuffers.isNotEmpty) {
        (jsonBuffers[0]! as Map<String, Object?>)['uri'] =
            'data:application/octet-stream;base64,${base64.encode(merged)}';
      }

      onDone(json);
    }
  }

  /// Writes the user data of [object] (an object, material, geometry or animation clip) into [objectDef]'s `extras`,
  /// and with the `includeCustomExtensions` option its `gltfExtensions` into its `extensions`.
  void serializeUserData(Object object, Map<String, Object?> objectDef) {
    final (userData, name) = switch (object) {
      Object3D() => (object.userData, object.name),
      Material() => (object.userData, object.name),
      BufferGeometry() => (object.userData, object.name),
      AnimationClip() => (object.userData, object.name),
      _ => (const <String, Object?>{}, ''),
    };

    if (userData.isEmpty) {
      return;
    }

    try {
      final json = _object3dJsonCopy(userData)! as Map<String, Object?>;

      if (options['includeCustomExtensions'] == true && json['gltfExtensions'] != null) {
        final extensions = (objectDef['extensions'] ??= <String, Object?>{}) as Map<String, Object?>;

        for (final MapEntry(:key, :value) in (json['gltfExtensions']! as Map<String, Object?>).entries) {
          extensions[key] = value;
          extensionsUsed[key] = true;
        }

        json.remove('gltfExtensions');
      }

      if (json.isNotEmpty) {
        objectDef['extras'] = json;
      }
    } catch (e) {
      warn("GLTFExporter: userData of '$name' won't be serialized because of JSON.stringify error - $e");
    }
  }

  /// Returns ids for buffer attributes.
  int getUID(BufferAttributeLike attribute, [bool isRelativeCopy = false]) {
    final uids = _uids.putIfAbsent(attribute, () => {true: _uid++, false: _uid++});
    return uids[isRelativeCopy]!;
  }

  /// Checks if normal attribute values are normalized.
  bool isNormalizedNormalAttribute(BufferAttributeLike normal) {
    if (_cache.attributesNormalized.containsKey(normal)) {
      return false;
    }

    final v = Vector3();

    for (var i = 0, il = normal.count; i < il; i++) {
      // 0.0005 is from glTF-validator
      if ((v.fromBufferAttribute(normal, i).length() - 1.0).abs() > 0.0005) {
        return false;
      }
    }

    return true;
  }

  /// Creates normalized normal buffer attribute.
  BufferAttributeLike createNormalizedNormalAttribute(BufferAttributeLike normal) {
    final cached = _cache.attributesNormalized[normal];

    if (cached != null) {
      return cached;
    }

    final attribute = normal.clone();
    final v = Vector3();

    for (var i = 0, il = attribute.count; i < il; i++) {
      v.fromBufferAttribute(attribute, i);

      if (v.x == 0 && v.y == 0 && v.z == 0) {
        // if values can't be normalized set (1, 0, 0)
        v.setX(1.0);
      } else {
        v.normalize();
      }

      attribute.setXYZ(i, v.x, v.y, v.z);
    }

    _cache.attributesNormalized[normal] = attribute;
    return attribute;
  }

  /// Applies a texture transform, if present, to the map definition. Requires the KHR_texture_transform extension.
  void applyTextureTransform(Map<String, Object?> mapDef, Texture texture) {
    var didTransform = false;
    final transformDef = <String, Object?>{};

    if (texture.offset.x != 0 || texture.offset.y != 0) {
      transformDef['offset'] = texture.offset.toArray();
      didTransform = true;
    }

    if (texture.rotation != 0) {
      transformDef['rotation'] = texture.rotation;
      didTransform = true;
    }

    if (texture.repeat.x != 1 || texture.repeat.y != 1) {
      transformDef['scale'] = texture.repeat.toArray();
      didTransform = true;
    }

    if (didTransform) {
      final extensions = (mapDef['extensions'] ??= <String, Object?>{}) as Map<String, Object?>;
      extensions['KHR_texture_transform'] = transformDef;
      extensionsUsed['KHR_texture_transform'] = true;
    }
  }

  /// The metalness and roughness maps as one texture: metalness in blue, roughness in green, as glTF stores them.
  Future<Texture> buildMetalRoughTextureAsync(Texture? metalnessMap, Texture? roughnessMap) async {
    if (identical(metalnessMap, roughnessMap)) {
      return metalnessMap!;
    }

    double Function(double) getEncodingConversion(Texture map) {
      if (map.colorSpace == SRGBColorSpace) {
        return (c) => (c < 0.04045) ? c * 0.0773993808 : math.pow(c * 0.9478672986 + 0.0521327014, 2.4).toDouble();
      }

      return (c) => c;
    }

    if (metalnessMap is CompressedTexture) {
      metalnessMap = await decompressTextureAsync(metalnessMap);
    }

    if (roughnessMap is CompressedTexture) {
      roughnessMap = await decompressTextureAsync(roughnessMap);
    }

    final metalness = metalnessMap?.image;
    final roughness = roughnessMap?.image;

    final width = math.max(_gltfExporterImageSize(metalness).width, _gltfExporterImageSize(roughness).width);
    final height = math.max(_gltfExporterImageSize(metalness).height, _gltfExporterImageSize(roughness).height);

    // The canvas filled with cyan: blue and green are replaced below, red stays at 0 and alpha at 255.
    final composite = Uint8List(width * height * 4);

    for (var i = 0; i < composite.length; i += 4) {
      composite
        ..[i + 1] = 255
        ..[i + 2] = 255
        ..[i + 3] = 255;
    }

    if (metalness != null) {
      final convert = getEncodingConversion(metalnessMap!);
      final data = _gltfExporterDrawImage(metalness, width, height);

      for (var i = 2; i < data.length; i += 4) {
        composite[i] = _gltfExporterClamped(convert(data[i] / 256) * 256);
      }
    }

    if (roughness != null) {
      final convert = getEncodingConversion(roughnessMap!);
      final data = _gltfExporterDrawImage(roughness, width, height);

      for (var i = 1; i < data.length; i += 4) {
        composite[i] = _gltfExporterClamped(convert(data[i] / 256) * 256);
      }
    }

    final reference = (metalnessMap ?? roughnessMap)!;
    final texture = reference.clone();

    texture.source = TextureSource(_gltfExporterCanvas().createImage(width, height, composite));
    texture.colorSpace = NoColorSpace;
    texture.channel = reference.channel;

    if (metalnessMap != null && roughnessMap != null && metalnessMap.channel != roughnessMap.channel) {
      warn('GLTFExporter: UV channels for metalnessMap and roughnessMap textures must match.');
    }

    warn('GLTFExporter: Merged metalnessMap and roughnessMap textures.');

    return texture;
  }

  /// Builds a copy of the given normal map with the red and/or green channels inverted (`color = 255 - color`). This
  /// is used to bake the sign of `material.normalScale` and the tangent-space convention into the texture, since glTF
  /// only supports OpenGL-style normal maps with a univariate, positive scale.
  ///
  /// [flipX] inverts the red channel (normal X), [flipY] the green channel (normal Y).
  Future<Texture> buildNormalMapTextureAsync(Texture normalMap, bool flipX, bool flipY) async {
    if (normalMap is CompressedTexture) {
      normalMap = await decompressTextureAsync(normalMap);
    }

    final image = normalMap.image!;
    final size = _gltfExporterImageSize(image);
    final data = _gltfExporterDrawImage(image, size.width, size.height);

    for (var i = 0; i < data.length; i += 4) {
      if (flipX) {
        data[i + 0] = 255 - data[i + 0];
      }

      if (flipY) {
        data[i + 1] = 255 - data[i + 1];
      }
    }

    final texture = normalMap.clone();
    texture.source = TextureSource(_gltfExporterCanvas().createImage(size.width, size.height, data));
    return texture;
  }

  /// A readable copy of a compressed [texture], through [textureUtils].
  Future<Texture> decompressTextureAsync(Texture texture, [double maxTextureSize = double.infinity]) async {
    final utils = textureUtils;

    if (utils == null) {
      throw EntError('ENT.GLTFExporter: setTextureUtils() must be called to process compressed textures.');
    }

    return utils.decompress(texture, maxTextureSize);
  }

  /// Process a buffer to append to the default one.
  int processBuffer(Uint8List buffer) {
    json['buffers'] ??= <Object?>[
      <String, Object?>{'byteLength': 0},
    ];

    // All buffers are merged before export.
    buffers.add(buffer);
    return 0;
  }

  /// Process and generate a BufferView of [count] items of [attribute] from [start], written as [componentType], with
  /// the [target] usage when given; returns its index.
  int processBufferView(BufferAttributeLike attribute, int componentType, int start, int count, [int? target]) {
    final bufferViews = _list('bufferViews');

    // Create a new dataview and dump the attribute's array into it
    final componentSize = switch (componentType) {
      _GLTFExporterConstants.BYTE || _GLTFExporterConstants.UNSIGNED_BYTE => 1,
      _GLTFExporterConstants.SHORT || _GLTFExporterConstants.UNSIGNED_SHORT => 2,
      _ => 4,
    };

    var byteStride = attribute.itemSize * componentSize;

    if (target == _GLTFExporterConstants.ARRAY_BUFFER) {
      // Each element of a vertex attribute MUST be aligned to 4-byte boundaries
      // inside a bufferView
      byteStride = (byteStride / 4).ceil() * 4;
    }

    final byteLength = _gltfExporterGetPaddedBufferSize(count * byteStride);
    final dataView = ByteData(byteLength);
    var offset = 0;

    for (var i = start; i < start + count; i++) {
      for (var a = 0; a < attribute.itemSize; a++) {
        final value = _gltfExporterComponent(attribute, i, a);

        // DataView's setters convert the number as JavaScript does: ToInt32, keeping the low bits.
        switch (componentType) {
          case _GLTFExporterConstants.FLOAT:
            dataView.setFloat32(offset, value, Endian.little);
          case _GLTFExporterConstants.INT:
            dataView.setInt32(offset, _jsToInt32(value), Endian.little);
          case _GLTFExporterConstants.UNSIGNED_INT:
            dataView.setUint32(offset, _jsToUint32(value), Endian.little);
          case _GLTFExporterConstants.SHORT:
            dataView.setInt16(offset, _jsToInt32(value).toSigned(16), Endian.little);
          case _GLTFExporterConstants.UNSIGNED_SHORT:
            dataView.setUint16(offset, _jsToInt32(value).toUnsigned(16), Endian.little);
          case _GLTFExporterConstants.BYTE:
            dataView.setInt8(offset, _jsToInt32(value).toSigned(8));
          case _GLTFExporterConstants.UNSIGNED_BYTE:
            dataView.setUint8(offset, _jsToInt32(value).toUnsigned(8));
        }

        offset += componentSize;
      }

      if (offset % byteStride != 0) {
        offset += byteStride - (offset % byteStride);
      }
    }

    final bufferViewDef = <String, Object?>{
      'buffer': processBuffer(dataView.buffer.asUint8List()),
      'byteOffset': byteOffset,
      'byteLength': byteLength,
    };

    if (target != null) {
      bufferViewDef['target'] = target;
    }

    if (target == _GLTFExporterConstants.ARRAY_BUFFER) {
      // Only define byteStride for vertex attributes.
      bufferViewDef['byteStride'] = byteStride;
    }

    byteOffset += byteLength;
    bufferViews.add(bufferViewDef);

    // @TODO Merge bufferViews where possible.
    return bufferViews.length - 1;
  }

  /// Process and generate a BufferView from encoded image bytes; returns its index.
  int processBufferViewImage(Uint8List bytes) {
    final bufferViews = _list('bufferViews');
    final buffer = _gltfExporterGetPaddedArrayBuffer(bytes);
    final bufferViewDef = <String, Object?>{
      'buffer': processBuffer(buffer),
      'byteOffset': byteOffset,
      'byteLength': buffer.length,
    };

    byteOffset += buffer.length;
    bufferViews.add(bufferViewDef);
    return bufferViews.length - 1;
  }

  /// Process [attribute] to generate an accessor of [count] items from [start] (all by default); [geometry], when
  /// given, sets the buffer view's target. Returns the accessor's index, or `null` when there is nothing to export.
  int? processAccessor(BufferAttributeLike attribute, [BufferGeometry? geometry, int? start, int? count]) {
    const types = {1: 'SCALAR', 2: 'VEC2', 3: 'VEC3', 4: 'VEC4', 9: 'MAT3', 16: 'MAT4'};

    // Detect the component type of the attribute array
    final array = attribute.array;
    final componentType = switch (array) {
      Float32List() => _GLTFExporterConstants.FLOAT,
      Int32List() => _GLTFExporterConstants.INT,
      Uint32List() => _GLTFExporterConstants.UNSIGNED_INT,
      Int16List() => _GLTFExporterConstants.SHORT,
      Uint16List() => _GLTFExporterConstants.UNSIGNED_SHORT,
      Int8List() => _GLTFExporterConstants.BYTE,
      Uint8List() => _GLTFExporterConstants.UNSIGNED_BYTE,
      _ => throw EntError(
        'ENT.GLTFExporter: Unsupported bufferAttribute component type: ${_typedArrayName(attribute.array)}',
      ),
    };

    start ??= 0;
    count ??= attribute.count;

    // Skip creating an accessor if the attribute doesn't have data to export
    if (count == 0) {
      return null;
    }

    final minMax = _gltfExporterGetMinMax(attribute, start, count);
    int? bufferViewTarget;

    // If geometry isn't provided, don't infer the target usage of the bufferView. For
    // animation samplers, target must not be set.
    if (geometry != null) {
      bufferViewTarget = identical(attribute, geometry.index)
          ? _GLTFExporterConstants.ELEMENT_ARRAY_BUFFER
          : _GLTFExporterConstants.ARRAY_BUFFER;
    }

    final bufferView = processBufferView(attribute, componentType, start, count, bufferViewTarget);

    final accessorDef = <String, Object?>{
      'bufferView': bufferView,
      'componentType': componentType,
      'count': count,
      'max': minMax.max,
      'min': minMax.min,
      'type': types[attribute.itemSize],
    };

    if (attribute.normalized) {
      accessorDef['normalized'] = true;
    }

    final accessors = _list('accessors')..add(accessorDef);
    return accessors.length - 1;
  }

  /// Process image: [image] with its texture's [format], turned over when [flipY], encoded as [mimeType]. Returns
  /// the index of the processed image in the "images" array.
  int processImage(Object? image, int format, bool flipY, [String mimeType = 'image/png']) {
    if (image == null) {
      throw EntError('ENT.GLTFExporter: No valid image data found. Unable to process texture.');
    }

    final cachedImages = _cache.images.putIfAbsent(image, () => {});
    final key = '$mimeType:flipY/$flipY';

    if (cachedImages[key] != null) {
      return cachedImages[key]!;
    }

    final images = _list('images');
    final imageDef = <String, Object?>{'mimeType': mimeType};

    final maxTextureSize = (options['maxTextureSize']! as num).toDouble();
    final size = _gltfExporterImageSize(image);
    final width = math.min(size.width.toDouble(), maxTextureSize).toInt();
    final height = math.min(size.height.toDouble(), maxTextureSize).toInt();
    final pixels = Uint8List(width * height * 4);

    if (image is DataImage) {
      if (format != RGBAFormat) {
        error('GLTFExporter: Only RGBAFormat is supported.', [format]);
      }

      if (size.width > maxTextureSize || size.height > maxTextureSize) {
        warn('GLTFExporter: Image size is bigger than maxTextureSize', [image]);
      }

      // putImageData writes the data as it is, at the canvas's top left: the canvas transform (flipY) does not apply,
      // and what lies outside the canvas is cut off.
      final data = image.data! as List<num>;

      for (var y = 0; y < math.min(height, size.height); y++) {
        for (var x = 0; x < math.min(width, size.width); x++) {
          for (var c = 0; c < 4; c++) {
            pixels[(y * width + x) * 4 + c] = data[(y * size.width + x) * 4 + c].toInt().clamp(0, 255);
          }
        }
      }
    } else {
      if (ImageUtils.platform?.isImage(image) != true) {
        throw EntError(
          'ENT.GLTFExporter: Invalid image type. Use HTMLImageElement, HTMLCanvasElement, ImageBitmap or '
          'OffscreenCanvas.',
        );
      }

      final drawn = _gltfExporterDrawImage(image, width, height);

      // The canvas is turned over (translate( 0, height ), scale( 1, -1 )) before the image is drawn.
      for (var y = 0; y < height; y++) {
        final from = flipY ? height - 1 - y : y;
        pixels.setRange(y * width * 4, (y + 1) * width * 4, drawn, from * width * 4);
      }
    }

    final encoded = _gltfExporterCanvas().toBlob(width, height, pixels, mimeType);

    if (options['binary'] == true) {
      pending.add(
        encoded.then((blob) => processBufferViewImage(blob)).then((bufferViewIndex) {
          imageDef['bufferView'] = bufferViewIndex;
        }),
      );
    } else {
      pending.add(
        encoded.then((blob) {
          imageDef['uri'] = 'data:$mimeType;base64,${base64.encode(blob)}';
        }),
      );
    }

    images.add(imageDef);
    final index = images.length - 1;
    cachedImages[key] = index;
    return index;
  }

  /// Process sampler; returns the index of the processed sampler in the "samplers" array.
  int processSampler(Texture map) {
    final samplers = _list('samplers');

    final samplerDef = <String, Object?>{
      'magFilter': _gltfExporterToGL[map.magFilter],
      'minFilter': _gltfExporterToGL[map.minFilter],
      'wrapS': _gltfExporterToGL[map.wrapS],
      'wrapT': _gltfExporterToGL[map.wrapT],
    };

    samplers.add(samplerDef);
    return samplers.length - 1;
  }

  /// Process texture; returns the index of the processed texture in the "textures" array.
  Future<int> processTextureAsync(Texture map) async {
    final cached = _cache.textures[map];

    if (cached != null) {
      return cached;
    }

    final textures = _list('textures');

    // make non-readable textures (e.g. CompressedTexture) readable by blitting them into a new texture
    if (map is CompressedTexture) {
      map = await decompressTextureAsync(map, (options['maxTextureSize']! as num).toDouble());
    }

    final mimeType = (map.userData['mimeType'] as String?) ?? 'image/png';

    final imageIndex = processImage(map.image, map.format, map.flipY, mimeType);

    final textureDef = <String, Object?>{'sampler': processSampler(map)};

    if (mimeType == 'image/webp') {
      final extensions = (textureDef['extensions'] ??= <String, Object?>{}) as Map<String, Object?>;
      extensions['EXT_texture_webp'] = <String, Object?>{'source': imageIndex};
      extensionsUsed['EXT_texture_webp'] = true;
      extensionsRequired['EXT_texture_webp'] = true;
    } else {
      textureDef['source'] = imageIndex;
    }

    if (map.name != '') {
      textureDef['name'] = map.name;
    }

    await _invokeAllAsync((ext) => ext.writeTexture(map, textureDef));

    textures.add(textureDef);
    final index = textures.length - 1;
    _cache.textures[map] = index;
    return index;
  }

  /// Process material
  ///
  /// [geometry] is the geometry the material is used with. Returns the index of the processed material in the
  /// "materials" array.
  Future<int?> processMaterialAsync(Material material, [BufferGeometry? geometry]) async {
    // Whether the geometry provides explicit tangents. The exported normal map depends on
    // this, so it is part of the material cache key.
    final hasTangent = geometry != null && geometry.hasAttribute('tangent');
    final normalMap = material['normalMap'] as Texture?;
    final cacheKey = normalMap != null ? '${material.uuid}:$hasTangent' : material.uuid;

    if (_cache.materials.containsKey(cacheKey)) {
      return _cache.materials[cacheKey];
    }

    final materials = _list('materials');

    // @QUESTION Should we avoid including any attribute that has the default value?
    final pbr = <String, Object?>{};
    final materialDef = <String, Object?>{'pbrMetallicRoughness': pbr};

    if (material is! MeshStandardMaterial && material is! MeshBasicMaterial) {
      warn('GLTFExporter: Use MeshStandardMaterial or MeshBasicMaterial for best results.');
    }

    // pbrMetallicRoughness.baseColorFactor
    final color = [...(material['color']! as Color).toArray(), material.opacity];

    if (!_gltfExporterEqualArray(color, const [1, 1, 1, 1])) {
      pbr['baseColorFactor'] = color;
    }

    if (material is MeshStandardMaterial) {
      pbr['metallicFactor'] = material.metalness;
      pbr['roughnessFactor'] = material.roughness;
    } else {
      pbr['metallicFactor'] = 0;
      pbr['roughnessFactor'] = 1;
    }

    // pbrMetallicRoughness.metallicRoughnessTexture
    final metalnessMap = material['metalnessMap'] as Texture?;
    final roughnessMap = material['roughnessMap'] as Texture?;

    if (metalnessMap != null || roughnessMap != null) {
      final metalRoughTexture = await buildMetalRoughTextureAsync(metalnessMap, roughnessMap);
      final metalRoughMapDef = <String, Object?>{
        'index': await processTextureAsync(metalRoughTexture),
        'texCoord': metalRoughTexture.channel,
      };
      applyTextureTransform(metalRoughMapDef, metalRoughTexture);
      pbr['metallicRoughnessTexture'] = metalRoughMapDef;
    }

    // pbrMetallicRoughness.baseColorTexture
    final map = material['map'] as Texture?;

    if (map != null) {
      final baseColorMapDef = <String, Object?>{'index': await processTextureAsync(map), 'texCoord': map.channel};
      applyTextureTransform(baseColorMapDef, map);
      pbr['baseColorTexture'] = baseColorMapDef;
    }

    final emissive = material['emissive'] as Color?;

    if (emissive != null) {
      final maxEmissiveComponent = [emissive.r, emissive.g, emissive.b].reduce(math.max);

      if (maxEmissiveComponent > 0) {
        materialDef['emissiveFactor'] = emissive.toArray();
      }

      // emissiveTexture
      final emissiveMap = material['emissiveMap'] as Texture?;

      if (emissiveMap != null) {
        final emissiveMapDef = <String, Object?>{
          'index': await processTextureAsync(emissiveMap),
          'texCoord': emissiveMap.channel,
        };
        applyTextureTransform(emissiveMapDef, emissiveMap);
        materialDef['emissiveTexture'] = emissiveMapDef;
      }
    }

    // normalTexture
    if (normalMap != null) {
      final normalScale = material['normalScale']! as Vector2;

      // glTF only supports OpenGL-style normal maps with a univariate, positive scale.
      // A negative `normalScale` component is baked into the texture by inverting the
      // corresponding channel. Meshes without explicit tangents use the opposite
      // green-channel convention, so the green channel is inverted in that case too.
      //
      // The no-tangent green flip is the counterpart of GLTFLoader, which negates
      // `normalScale.y` on import for the same case.
      final flipX = normalScale.x < 0;
      final flipY = hasTangent ? normalScale.y < 0 : normalScale.y > 0;
      var exported = normalMap;

      if (flipX || flipY) {
        final cachedVariants = _cache.normalMaps.putIfAbsent(normalMap, () => {});
        final variant = '$flipX:$flipY';
        exported = cachedVariants[variant] ??= await buildNormalMapTextureAsync(normalMap, flipX, flipY);
      }

      final normalMapDef = <String, Object?>{
        'index': await processTextureAsync(exported),
        'texCoord': normalMap.channel,
      };

      if (normalScale.x.abs() != 1) {
        // glTF normal scale is univariate. The magnitude of `x` is used; the sign of
        // both components has already been baked into the texture above.
        normalMapDef['scale'] = normalScale.x.abs();
      }

      applyTextureTransform(normalMapDef, normalMap);
      materialDef['normalTexture'] = normalMapDef;
    }

    // occlusionTexture
    final aoMap = material['aoMap'] as Texture?;

    if (aoMap != null) {
      final occlusionMapDef = <String, Object?>{'index': await processTextureAsync(aoMap), 'texCoord': aoMap.channel};
      final aoMapIntensity = material['aoMapIntensity']! as double;

      if (aoMapIntensity != 1.0) {
        occlusionMapDef['strength'] = aoMapIntensity;
      }

      applyTextureTransform(occlusionMapDef, aoMap);
      materialDef['occlusionTexture'] = occlusionMapDef;
    }

    // alphaMode
    if (material.transparent) {
      materialDef['alphaMode'] = 'BLEND';
    } else {
      if (material.alphaTest > 0.0) {
        materialDef['alphaMode'] = 'MASK';
        materialDef['alphaCutoff'] = material.alphaTest;
      }
    }

    // doubleSided
    if (material.side == DoubleSide) {
      materialDef['doubleSided'] = true;
    }

    if (material.name != '') {
      materialDef['name'] = material.name;
    }

    serializeUserData(material, materialDef);

    await _invokeAllAsync((ext) => ext.writeMaterialAsync(material, materialDef));

    materials.add(materialDef);
    final index = materials.length - 1;
    _cache.materials[cacheKey] = index;
    return index;
  }

  /// Process mesh: a [Mesh], [Line] or [Points]. Returns the index of the processed mesh in the "meshes" array.
  Future<int?> processMeshAsync(Object3D mesh) async {
    final (geometry, material) = switch (mesh) {
      Mesh() => (mesh.geometry, mesh.material),
      Line() => (mesh.geometry, mesh.material),
      Points() => (mesh.geometry, mesh.material),
      _ => throw ArgumentError.value(mesh, 'mesh', 'not a Mesh, Line or Points'),
    };

    final meshCacheKeyParts = [geometry.uuid];

    if (material is List) {
      for (var i = 0, l = material.length; i < l; i++) {
        meshCacheKeyParts.add((material[i] as Material).uuid);
      }
    } else {
      meshCacheKeyParts.add((material! as Material).uuid);
    }

    final meshCacheKey = meshCacheKeyParts.join(':');

    if (_cache.meshes.containsKey(meshCacheKey)) {
      return _cache.meshes[meshCacheKey];
    }

    int mode;

    // Use the correct mode
    if (mesh is LineSegments) {
      mode = _GLTFExporterConstants.LINES;
    } else if (mesh is LineLoop) {
      mode = _GLTFExporterConstants.LINE_LOOP;
    } else if (mesh is Line) {
      mode = _GLTFExporterConstants.LINE_STRIP;
    } else if (mesh is Points) {
      mode = _GLTFExporterConstants.POINTS;
    } else if (material is Material && material['wireframe'] == true) {
      mode = _GLTFExporterConstants.LINES;
    } else {
      mode = _GLTFExporterConstants.TRIANGLES;
    }

    final meshDef = <String, Object?>{};
    final attributes = <String, Object?>{};
    final primitives = <Object?>[];
    final targets = <Object?>[];

    // Conversion between attributes names in Ent and gltf spec
    const nameConversion = {
      'uv': 'TEXCOORD_0',
      'uv1': 'TEXCOORD_1',
      'uv2': 'TEXCOORD_2',
      'uv3': 'TEXCOORD_3',
      'color': 'COLOR_0',
      'skinWeight': 'WEIGHTS_0',
      'skinIndex': 'JOINTS_0',
    };

    final originalNormal = geometry.getAttribute('normal');

    if (originalNormal != null && !isNormalizedNormalAttribute(originalNormal)) {
      warn('GLTFExporter: Creating normalized normal attribute from the non-normalized one.');
      geometry.setAttribute('normal', createNormalizedNormalAttribute(originalNormal));
    }

    // @QUESTION Detect if .vertexColors = true?
    // For every attribute create an accessor
    BufferAttributeLike? modifiedAttribute;
    final validVertexAttributes = RegExp(r'^(POSITION|NORMAL|TANGENT|TEXCOORD_\d+|COLOR_\d+|JOINTS_\d+|WEIGHTS_\d+)$');

    for (final MapEntry(key: name, value: attribute) in geometry.attributes.entries.toList()) {
      // Ignore morph target attributes, which are exported later.
      if (name.length >= 5 && name.substring(0, 5) == 'morph') {
        continue;
      }

      var attributeName = nameConversion[name] ?? name.toUpperCase();

      // Prefix all geometry attributes except the ones specifically
      // listed in the spec; non-spec attributes are considered custom.
      if (!validVertexAttributes.hasMatch(attributeName) && !attributeName.startsWith('_')) {
        attributeName = '_$attributeName';
      }

      if (_cache.attributes.containsKey(getUID(attribute))) {
        attributes[attributeName] = _cache.attributes[getUID(attribute)];
        continue;
      }

      // Enforce glTF vertex attribute requirements:
      // - JOINTS_0 must be UNSIGNED_BYTE or UNSIGNED_SHORT
      // - Only custom attributes may be INT or UNSIGNED_INT
      modifiedAttribute = null;
      final array = attribute.array;

      if (attributeName == 'JOINTS_0' && array is! Uint16List && array is! Uint8List) {
        warn('GLTFExporter: Attribute "skinIndex" converted to type UNSIGNED_SHORT.');
        modifiedAttribute = GLTFExporterUtils.toTypedBufferAttribute(attribute, 'Uint16Array');
      } else if ((array is Uint32List || array is Int32List) && !attributeName.startsWith('_')) {
        warn('GLTFExporter: Attribute "$attributeName" converted to type FLOAT.');
        modifiedAttribute = GLTFExporterUtils.toTypedBufferAttribute(attribute, 'Float32Array');
      }

      final accessor = processAccessor(modifiedAttribute ?? attribute, geometry);

      if (accessor != null) {
        if (!attributeName.startsWith('_')) {
          detectMeshQuantization(attributeName, attribute);
        }

        attributes[attributeName] = accessor;
        _cache.attributes[getUID(attribute)] = accessor;
      }
    }

    if (originalNormal != null) {
      geometry.setAttribute('normal', originalNormal);
    }

    // Skip if no exportable attributes found
    if (attributes.isEmpty) {
      return null;
    }

    // Morph targets
    final morphTargetInfluences = mesh['morphTargetInfluences'] as List<double>?;

    if (morphTargetInfluences != null && morphTargetInfluences.isNotEmpty) {
      final weights = <Object?>[];
      final targetNames = <Object?>[];
      final reverseDictionary = <int, String>{};
      final morphTargetDictionary = mesh['morphTargetDictionary'] as Map<String, int>?;

      if (morphTargetDictionary != null) {
        for (final MapEntry(:key, :value) in morphTargetDictionary.entries) {
          reverseDictionary[value] = key;
        }
      }

      for (var i = 0; i < morphTargetInfluences.length; ++i) {
        final target = <String, Object?>{};
        var warned = false;

        for (final attributeName in geometry.morphAttributes.keys) {
          // glTF 2.0 morph supports only POSITION/NORMAL/TANGENT.
          // Ent doesn't support TANGENT yet.
          if (attributeName != 'position' && attributeName != 'normal') {
            if (!warned) {
              warn('GLTFExporter: Only POSITION and NORMAL morph are supported.');
              warned = true;
            }

            continue;
          }

          final attribute = geometry.morphAttributes[attributeName]![i];
          final gltfAttributeName = attributeName.toUpperCase();

          // Ent's morph attribute has absolute values while the one of glTF has relative values.
          //
          // glTF 2.0 Specification:
          // https://github.com/KhronosGroup/glTF/tree/master/specification/2.0#morph-targets
          final baseAttribute = geometry.attributes[attributeName]!;

          if (_cache.attributes.containsKey(getUID(attribute, true))) {
            target[gltfAttributeName] = _cache.attributes[getUID(attribute, true)];
            continue;
          }

          // Clones attribute not to override
          final relativeAttribute = attribute.clone();

          if (!geometry.morphTargetsRelative) {
            for (var j = 0, jl = attribute.count; j < jl; j++) {
              for (var a = 0; a < attribute.itemSize; a++) {
                if (a == 0) {
                  relativeAttribute.setX(j, attribute.getX(j) - baseAttribute.getX(j));
                }

                if (a == 1) {
                  relativeAttribute.setY(j, attribute.getY(j) - baseAttribute.getY(j));
                }

                if (a == 2) {
                  relativeAttribute.setZ(j, attribute.getZ(j) - baseAttribute.getZ(j));
                }

                if (a == 3) {
                  relativeAttribute.setW(j, attribute.getW(j) - baseAttribute.getW(j));
                }
              }
            }
          }

          target[gltfAttributeName] = processAccessor(relativeAttribute, geometry);
          _cache.attributes[getUID(baseAttribute, true)] = target[gltfAttributeName] as int?;
        }

        targets.add(target);

        weights.add(morphTargetInfluences[i]);

        if (morphTargetDictionary != null) {
          targetNames.add(reverseDictionary[i]);
        }
      }

      meshDef['weights'] = weights;

      if (targetNames.isNotEmpty) {
        meshDef['extras'] = <String, Object?>{'targetNames': targetNames};
      }
    }

    final isMultiMaterial = material is List;

    if (isMultiMaterial && geometry.groups.isEmpty) {
      return null;
    }

    var didForceIndices = false;

    if (isMultiMaterial && geometry.index == null) {
      final indices = <int>[];

      for (var i = 0, il = geometry.attributes['position']!.count; i < il; i++) {
        indices.add(i);
      }

      geometry.setIndex(indices);
      didForceIndices = true;
    }

    final materials = isMultiMaterial ? material.cast<Material?>() : [material as Material?];

    // A single material draws the whole geometry: the reference's group `{ materialIndex: 0 }` without start or count.
    final groups = isMultiMaterial
        ? [for (final group in geometry.groups) (group.materialIndex, group.start, group.count)]
        : [(0, null, null)];

    for (var i = 0, il = groups.length; i < il; i++) {
      final (materialIndex, start, count) = groups[i];
      final primitive = <String, Object?>{'mode': mode, 'attributes': attributes};

      serializeUserData(geometry, primitive);

      if (targets.isNotEmpty) {
        primitive['targets'] = targets;
      }

      final index = geometry.index;

      if (index != null) {
        Object cacheKey = getUID(index);

        if (start != null || count != null) {
          cacheKey = '$cacheKey:$start:$count';
        }

        if (_cache.attributes.containsKey(cacheKey)) {
          primitive['indices'] = _cache.attributes[cacheKey];
        } else {
          primitive['indices'] = processAccessor(index, geometry, start, count);
          _cache.attributes[cacheKey] = primitive['indices'] as int?;
        }

        if (primitive['indices'] == null) {
          primitive.remove('indices');
        }
      }

      final materialIndexValue = (materialIndex! as num).toInt();
      final groupMaterial = materialIndexValue < materials.length ? materials[materialIndexValue] : null;

      // The reference fails reading the missing material.
      if (groupMaterial == null) {
        throw EntError('ENT.GLTFExporter: No material at index $materialIndexValue for a group of "${mesh.name}".');
      }

      final materialIndexDef = await processMaterialAsync(groupMaterial, geometry);

      if (materialIndexDef != null) {
        primitive['material'] = materialIndexDef;
      }

      primitives.add(primitive);
    }

    if (didForceIndices) {
      geometry.setIndex(null);
    }

    meshDef['primitives'] = primitives;

    final meshes = _list('meshes');

    await _invokeAllAsync((ext) async => ext.writeMesh(mesh, meshDef));

    meshes.add(meshDef);
    final index = meshes.length - 1;
    _cache.meshes[meshCacheKey] = index;
    return index;
  }

  /// If a vertex attribute with a
  /// [non-standard data type](https://registry.khronos.org/glTF/specs/2.0/glTF-2.0.html#meshes-overview)
  /// is used, it is checked whether it is a valid data type according to the
  /// [KHR_mesh_quantization](https://github.com/KhronosGroup/glTF/blob/main/extensions/2.0/Khronos/KHR_mesh_quantization/README.md)
  /// extension. In this case the extension is automatically added to the list of used extensions.
  void detectMeshQuantization(String attributeName, BufferAttributeLike attribute) {
    if (extensionsUsed[_gltfExporterQuantization] == true) {
      return;
    }

    var attrType = switch (attribute.array) {
      Int8List() => 'byte',
      Uint8List() => 'unsigned byte',
      Int16List() => 'short',
      Uint16List() => 'unsigned short',
      _ => null,
    };

    if (attrType == null) {
      return;
    }

    if (attribute.normalized) {
      attrType += ' normalized';
    }

    final attrNamePrefix = attributeName.split('_').first;

    if (_gltfExporterQuantizationTypes[attrNamePrefix]?.contains(attrType) ?? false) {
      extensionsUsed[_gltfExporterQuantization] = true;
      extensionsRequired[_gltfExporterQuantization] = true;
    }
  }

  /// Process camera; returns the index of the processed camera in the "cameras" array.
  int processCamera(Camera camera) {
    final cameras = _list('cameras');
    final cameraDef = <String, Object?>{};

    if (camera is OrthographicCamera) {
      cameraDef['type'] = 'orthographic';
      cameraDef['orthographic'] = <String, Object?>{
        'xmag': camera.right,
        'ymag': camera.top,
        'zfar': camera.far <= 0 ? 0.001 : camera.far,
        'znear': camera.near < 0 ? 0 : camera.near,
      };
    } else {
      final perspective = camera as PerspectiveCamera;
      cameraDef['type'] = 'perspective';
      cameraDef['perspective'] = <String, Object?>{
        'aspectRatio': perspective.aspect,
        'yfov': MathUtils.degToRad(perspective.fov),
        'zfar': perspective.far <= 0 ? 0.001 : perspective.far,
        'znear': perspective.near < 0 ? 0 : perspective.near,
      };
    }

    // Question: Is saving "type" as name intentional?
    if (camera.name != '') {
      cameraDef['name'] = camera.type;
    }

    cameras.add(cameraDef);
    return cameras.length - 1;
  }

  /// Creates glTF animation entry from AnimationClip object; [root] is the object the clip animates.
  ///
  /// Status:
  /// - Only properties listed in PATH_PROPERTIES may be animated.
  int processAnimation(AnimationClip clip, Object3D root) {
    final animations = _list('animations');

    clip = GLTFExporterUtils.mergeMorphTargetTracks(clip.clone(), root);

    final tracks = clip.tracks;
    final channels = <Object?>[];
    final samplers = <Object?>[];

    for (var i = 0; i < tracks.length; ++i) {
      final track = tracks[i];
      final trackBinding = PropertyBinding.parseTrackName(track.name);
      var trackNode = PropertyBinding.findNode(root, trackBinding['nodeName']);
      final trackProperty = _gltfExporterPathProperties[trackBinding['propertyName']];

      if (trackBinding['objectName'] == 'bones') {
        if (trackNode is SkinnedMesh) {
          trackNode = trackNode.skeleton!.getBoneByName(trackBinding['objectIndex']! as String);
        } else {
          trackNode = null;
        }
      }

      if (trackNode is! Object3D || trackProperty == null) {
        warn('GLTFExporter: Could not export animation track "${track.name}".');
        continue;
      }

      const inputItemSize = 1;
      var outputItemSize = track.values.length / track.times.length;

      if (trackProperty == _gltfExporterPathProperties['morphTargetInfluences']) {
        outputItemSize /= (trackNode['morphTargetInfluences']! as List).length;
      }

      String interpolation;

      // @TODO export CubicInterpolant(InterpolateSmooth) as CUBICSPLINE

      // Detecting glTF cubic spline interpolant by checking factory method's special property
      // GLTFCubicSplineInterpolant is a custom interpolant and track doesn't return
      // valid value from .getInterpolation().
      if (_gltfCubicSplineFactories[track.interpolantFactory!] == true) {
        interpolation = 'CUBICSPLINE';

        // itemSize of CUBICSPLINE keyframe is 9
        // (VEC3 * 3: inTangent, splineVertex, and outTangent)
        // but needs to be stored as VEC3 so dividing by 3 here.
        outputItemSize /= 3;
      } else if (track.getInterpolation() == InterpolateDiscrete) {
        interpolation = 'STEP';
      } else {
        interpolation = 'LINEAR';
      }

      samplers.add(<String, Object?>{
        'input': processAccessor(BufferAttribute(track.times, inputItemSize)),
        'output': processAccessor(BufferAttribute(track.values as List<num>, outputItemSize.toInt())),
        'interpolation': interpolation,
      });

      channels.add(<String, Object?>{
        'sampler': samplers.length - 1,
        'target': <String, Object?>{'node': nodeMap[trackNode], 'path': trackProperty},
      });
    }

    final animationDef = <String, Object?>{
      'name': clip.name != '' ? clip.name : 'clip_${animations.length}',
      'samplers': samplers,
      'channels': channels,
    };

    serializeUserData(clip, animationDef);

    animations.add(animationDef);
    return animations.length - 1;
  }

  /// Writes the skin of [object]; returns its index, or `null` without a skeleton or bones.
  int? processSkin(SkinnedMesh object) {
    final node = _list('nodes')[nodeMap[object]!]! as Map<String, Object?>;

    final skeleton = object.skeleton;

    if (skeleton == null) {
      return null;
    }

    if (skeleton.bones.isEmpty) {
      return null;
    }

    final rootJoint = skeleton.bones[0];

    final joints = <Object?>[];
    final inverseBindMatrices = Float32List(skeleton.bones.length * 16);
    final temporaryBoneInverse = Matrix4();

    for (var i = 0; i < skeleton.bones.length; ++i) {
      joints.add(nodeMap[skeleton.bones[i]]);
      temporaryBoneInverse.copy(skeleton.boneInverses[i]);
      temporaryBoneInverse.multiply(object.bindMatrix).toArray(inverseBindMatrices, i * 16);
    }

    final skins = _list('skins')
      ..add(<String, Object?>{
        'inverseBindMatrices': processAccessor(BufferAttribute(inverseBindMatrices, 16)),
        'joints': joints,
        'skeleton': nodeMap[rootJoint],
      });

    final skinIndex = skins.length - 1;
    node['skin'] = skinIndex;
    return skinIndex;
  }

  /// Process Object3D node; returns the index of the node in the nodes list.
  Future<int?> processNodeAsync(Object3D object) async {
    final nodes = _list('nodes');

    // Handle pivot by creating a container node
    if (object.pivot != null) {
      return _processNodeWithPivotAsync(object);
    }

    final nodeDef = <String, Object?>{};

    if (options['trs'] == true) {
      final rotation = object.quaternion.toArray();
      final position = object.position.toArray();
      final scale = object.scale.toArray();

      if (!_gltfExporterEqualArray(rotation, const [0, 0, 0, 1])) {
        nodeDef['rotation'] = rotation;
      }

      if (!_gltfExporterEqualArray(position, const [0, 0, 0])) {
        nodeDef['translation'] = position;
      }

      if (!_gltfExporterEqualArray(scale, const [1, 1, 1])) {
        nodeDef['scale'] = scale;
      }
    } else {
      if (object.matrixAutoUpdate) {
        object.updateMatrix();
      }

      if (!_gltfExporterIsIdentityMatrix(object.matrix)) {
        nodeDef['matrix'] = object.matrix.elements.toList();
      }
    }

    // We don't export empty strings name because it represents no-name in Ent.
    if (object.name != '') {
      nodeDef['name'] = object.name;
    }

    serializeUserData(object, nodeDef);

    if (object is Mesh || object is Line || object is Points) {
      final meshIndex = await processMeshAsync(object);

      if (meshIndex != null) {
        nodeDef['mesh'] = meshIndex;
      }
    } else if (object is Camera) {
      nodeDef['camera'] = processCamera(object);
    }

    if (object is SkinnedMesh) {
      skins.add(object);
    }

    nodes.add(nodeDef);
    final nodeIndex = nodes.length - 1;
    nodeMap[object] = nodeIndex;

    if (object.children.isNotEmpty) {
      final children = <Object?>[];

      for (var i = 0, l = object.children.length; i < l; i++) {
        final child = object.children[i];

        if (child.visible || options['onlyVisible'] == false) {
          final childNodeIndex = await processNodeAsync(child);

          if (childNodeIndex != null) {
            children.add(childNodeIndex);
          }
        }
      }

      if (children.isNotEmpty) {
        nodeDef['children'] = children;
      }
    }

    await _invokeAllAsync((ext) async => ext.writeNode(object, nodeDef));

    return nodeIndex;
  }

  /// Process Object3D node with pivot using container approach; returns the index of the container node.
  Future<int> _processNodeWithPivotAsync(Object3D object) async {
    final nodes = _list('nodes');
    final pivot = object.pivot!;

    // Container node: holds position + pivot offset, rotation, scale
    // Animations will target this node
    final containerDef = <String, Object?>{};

    final rotation = object.quaternion.toArray();
    final position = [object.position.x + pivot.x, object.position.y + pivot.y, object.position.z + pivot.z];
    final scale = object.scale.toArray();

    if (!_gltfExporterEqualArray(rotation, const [0, 0, 0, 1])) {
      containerDef['rotation'] = rotation;
    }

    if (!_gltfExporterEqualArray(position, const [0, 0, 0])) {
      containerDef['translation'] = position;
    }

    if (!_gltfExporterEqualArray(scale, const [1, 1, 1])) {
      containerDef['scale'] = scale;
    }

    // Store pivot in extras for round-trip reconstruction
    containerDef['extras'] = <String, Object?>{'pivot': pivot.toArray()};

    if (object.name != '') {
      containerDef['name'] = object.name;
    }

    serializeUserData(object, containerDef);

    nodes.add(containerDef);
    final containerIndex = nodes.length - 1;

    // Map original object to container so animations target it
    nodeMap[object] = containerIndex;

    // Child node: holds mesh with -pivot offset
    final childDef = <String, Object?>{};
    final childPosition = [-pivot.x, -pivot.y, -pivot.z];

    if (!_gltfExporterEqualArray(childPosition, const [0, 0, 0])) {
      childDef['translation'] = childPosition;
    }

    if (object is Mesh || object is Line || object is Points) {
      final meshIndex = await processMeshAsync(object);

      if (meshIndex != null) {
        childDef['mesh'] = meshIndex;
      }
    } else if (object is Camera) {
      childDef['camera'] = processCamera(object);
    }

    if (object is SkinnedMesh) {
      skins.add(object);
    }

    nodes.add(childDef);
    final childIndex = nodes.length - 1;

    // Build children array for container
    final containerChildren = <Object?>[childIndex];

    // Process object's children as children of the child node
    if (object.children.isNotEmpty) {
      final grandchildren = <Object?>[];

      for (var i = 0, l = object.children.length; i < l; i++) {
        final child = object.children[i];

        if (child.visible || options['onlyVisible'] == false) {
          final childNodeIndex = await processNodeAsync(child);

          if (childNodeIndex != null) {
            grandchildren.add(childNodeIndex);
          }
        }
      }

      if (grandchildren.isNotEmpty) {
        childDef['children'] = grandchildren;
      }
    }

    containerDef['children'] = containerChildren;

    await _invokeAllAsync((ext) async => ext.writeNode(object, containerDef));

    return containerIndex;
  }

  /// Process Scene
  Future<void> processSceneAsync(Scene scene) async {
    if (json['scenes'] == null) {
      json['scenes'] = <Object?>[];
      json['scene'] = 0;
    }

    final sceneDef = <String, Object?>{};

    if (scene.name != '') {
      sceneDef['name'] = scene.name;
    }

    _list('scenes').add(sceneDef);

    final nodes = <Object?>[];

    for (var i = 0, l = scene.children.length; i < l; i++) {
      final child = scene.children[i];

      if (child.visible || options['onlyVisible'] == false) {
        final nodeIndex = await processNodeAsync(child);

        if (nodeIndex != null) {
          nodes.add(nodeIndex);
        }
      }
    }

    if (nodes.isNotEmpty) {
      sceneDef['nodes'] = nodes;
    }

    serializeUserData(scene, sceneDef);
  }

  /// Creates a Scene to hold a list of objects and parse it
  Future<void> processObjectsAsync(List<Object3D> objects) async {
    final scene = Scene()..name = 'AuxScene';

    for (var i = 0; i < objects.length; i++) {
      // We push directly to children instead of calling `add` to prevent
      // modify the .parent and break its original scene and hierarchy
      scene.children.add(objects[i]);
    }

    await processSceneAsync(scene);
  }

  /// Writes [input], an [Object3D] or a list of them.
  Future<void> processInputAsync(Object input) async {
    final inputs = input is List ? input.cast<Object3D>() : [input as Object3D];

    await _invokeAllAsync((ext) async => ext.beforeParse(inputs));

    final objectsWithoutScene = <Object3D>[];

    for (var i = 0; i < inputs.length; i++) {
      final object = inputs[i];

      if (object is Scene) {
        await processSceneAsync(object);
      } else {
        objectsWithoutScene.add(object);
      }
    }

    if (objectsWithoutScene.isNotEmpty) {
      await processObjectsAsync(objectsWithoutScene);
    }

    for (var i = 0; i < skins.length; ++i) {
      processSkin(skins[i]);
    }

    final animations = options['animations']! as List;

    // animations
    if (inputs.length == 1) {
      // default: single input, flat animations array
      for (var i = 0; i < animations.length; ++i) {
        processAnimation(animations[i] as AnimationClip, inputs[0]);
      }
    } else {
      // multi-input with multi-dimensional animations array
      for (var i = 0; i < inputs.length; i++) {
        final clips = i < animations.length ? (animations[i] as List?) ?? const [] : const [];

        for (var j = 0; j < clips.length; ++j) {
          processAnimation(clips[j] as AnimationClip, inputs[i]);
        }
      }
    }

    await _invokeAllAsync((ext) async => ext.afterParse(inputs));
  }

  Future<void> _invokeAllAsync(Future<void> Function(GLTFExporterPlugin ext) func) async {
    for (var i = 0, il = plugins.length; i < il; i++) {
      await func(plugins[i]);
    }
  }
}

/// Punctual Lights Extension
///
/// Specification: https://github.com/KhronosGroup/glTF/tree/master/extensions/2.0/Khronos/KHR_lights_punctual
class _GLTFExporterLightExtension extends GLTFExporterPlugin {
  _GLTFExporterLightExtension(this.writer);

  final GLTFWriter writer;

  @override
  String get name => 'KHR_lights_punctual';

  @override
  void writeNode(Object3D light, Map<String, Object?> nodeDef) {
    if (light is! Light) {
      return;
    }

    if (light is! DirectionalLight && light is! PointLight && light is! SpotLight) {
      warn('GLTFExporter: Only directional, point, and spot lights are supported.', [light]);
      return;
    }

    final json = writer.json;
    final extensionsUsed = writer.extensionsUsed;

    final lightDef = <String, Object?>{};

    if (light.name != '') {
      lightDef['name'] = light.name;
    }

    lightDef['color'] = light.color.toArray();

    lightDef['intensity'] = light.intensity;

    double? decay;
    Object3D? target;

    if (light is DirectionalLight) {
      lightDef['type'] = 'directional';
      target = light.target;
    } else if (light is PointLight) {
      lightDef['type'] = 'point';

      if (light.distance > 0) {
        lightDef['range'] = light.distance;
      }

      decay = light.decay;
    } else if (light is SpotLight) {
      lightDef['type'] = 'spot';

      if (light.distance > 0) {
        lightDef['range'] = light.distance;
      }

      lightDef['spot'] = <String, Object?>{
        'innerConeAngle': (1.0 - light.penumbra) * light.angle,
        'outerConeAngle': light.angle,
      };
      decay = light.decay;
      target = light.target;
    }

    if (decay != null && decay != 2) {
      warn(
        'GLTFExporter: Light decay may be lost. glTF is physically-based, '
        'and expects light.decay=2.',
      );
    }

    if (target != null &&
        (!identical(target.parent, light) ||
            target.position.x != 0 ||
            target.position.y != 0 ||
            target.position.z != -1)) {
      warn(
        'GLTFExporter: Light direction may be lost. For best results, '
        'make light.target a child of the light with position 0,0,-1.',
      );
    }

    if (extensionsUsed[name] != true) {
      final extensions = (json['extensions'] ??= <String, Object?>{}) as Map<String, Object?>;
      extensions[name] = <String, Object?>{'lights': <Object?>[]};
      extensionsUsed[name] = true;
    }

    final lights = ((json['extensions']! as Map<String, Object?>)[name]! as Map<String, Object?>)['lights']! as List;
    lights.add(lightDef);

    final extensions = (nodeDef['extensions'] ??= <String, Object?>{}) as Map<String, Object?>;
    extensions[name] = <String, Object?>{'light': lights.length - 1};
  }
}

/// Writes [extensionDef] as [name] into [materialDef]'s extensions and marks it used.
void _gltfExporterWriteExtension(
  GLTFWriter writer,
  String name,
  Map<String, Object?> materialDef,
  Map<String, Object?> extensionDef,
) {
  final extensions = (materialDef['extensions'] ??= <String, Object?>{}) as Map<String, Object?>;
  extensions[name] = extensionDef;
  writer.extensionsUsed[name] = true;
}

/// The texture info of [map] for a material: its texture's index, its UV channel and its transform.
Future<Map<String, Object?>> _gltfExporterMapDef(GLTFWriter writer, Texture map, {bool channel = true}) async {
  final mapDef = <String, Object?>{'index': await writer.processTextureAsync(map)};

  if (channel) {
    mapDef['texCoord'] = map.channel;
  }

  writer.applyTextureTransform(mapDef, map);
  return mapDef;
}

/// Unlit Materials Extension
///
/// Specification: https://github.com/KhronosGroup/glTF/tree/master/extensions/2.0/Khronos/KHR_materials_unlit
class _GLTFExporterMaterialsUnlitExtension extends GLTFExporterPlugin {
  _GLTFExporterMaterialsUnlitExtension(this.writer);

  final GLTFWriter writer;

  @override
  String get name => 'KHR_materials_unlit';

  @override
  Future<void> writeMaterialAsync(Material material, Map<String, Object?> materialDef) async {
    if (material is! MeshBasicMaterial) {
      return;
    }

    final extensions = (materialDef['extensions'] ??= <String, Object?>{}) as Map<String, Object?>;
    extensions[name] = <String, Object?>{};

    writer.extensionsUsed[name] = true;

    final pbr = materialDef['pbrMetallicRoughness']! as Map<String, Object?>;
    pbr['metallicFactor'] = 0.0;
    pbr['roughnessFactor'] = 0.9;
  }
}

/// Clearcoat Materials Extension
///
/// Specification: https://github.com/KhronosGroup/glTF/tree/master/extensions/2.0/Khronos/KHR_materials_clearcoat
class _GLTFExporterMaterialsClearcoatExtension extends GLTFExporterPlugin {
  _GLTFExporterMaterialsClearcoatExtension(this.writer);

  final GLTFWriter writer;

  @override
  String get name => 'KHR_materials_clearcoat';

  @override
  Future<void> writeMaterialAsync(Material material, Map<String, Object?> materialDef) async {
    if (material is! MeshPhysicalMaterial) {
      return;
    }

    if (material.clearcoat == 0) {
      return;
    }

    final extensionDef = <String, Object?>{};

    extensionDef['clearcoatFactor'] = material.clearcoat;

    final clearcoatMap = material.clearcoatMap;

    if (clearcoatMap != null) {
      extensionDef['clearcoatTexture'] = await _gltfExporterMapDef(writer, clearcoatMap);
    }

    extensionDef['clearcoatRoughnessFactor'] = material.clearcoatRoughness;

    final clearcoatRoughnessMap = material.clearcoatRoughnessMap;

    if (clearcoatRoughnessMap != null) {
      extensionDef['clearcoatRoughnessTexture'] = await _gltfExporterMapDef(writer, clearcoatRoughnessMap);
    }

    final clearcoatNormalMap = material.clearcoatNormalMap;

    if (clearcoatNormalMap != null) {
      final clearcoatNormalMapDef = <String, Object?>{
        'index': await writer.processTextureAsync(clearcoatNormalMap),
        'texCoord': clearcoatNormalMap.channel,
      };

      if (material.clearcoatNormalScale.x != 1) {
        clearcoatNormalMapDef['scale'] = material.clearcoatNormalScale.x;
      }

      writer.applyTextureTransform(clearcoatNormalMapDef, clearcoatNormalMap);
      extensionDef['clearcoatNormalTexture'] = clearcoatNormalMapDef;
    }

    _gltfExporterWriteExtension(writer, name, materialDef, extensionDef);
  }
}

/// Materials dispersion Extension
///
/// Specification: https://github.com/KhronosGroup/glTF/tree/main/extensions/2.0/Khronos/KHR_materials_dispersion
class _GLTFExporterMaterialsDispersionExtension extends GLTFExporterPlugin {
  _GLTFExporterMaterialsDispersionExtension(this.writer);

  final GLTFWriter writer;

  @override
  String get name => 'KHR_materials_dispersion';

  @override
  Future<void> writeMaterialAsync(Material material, Map<String, Object?> materialDef) async {
    if (material is! MeshPhysicalMaterial) {
      return;
    }

    if (material.dispersion == 0) {
      return;
    }

    _gltfExporterWriteExtension(writer, name, materialDef, {'dispersion': material.dispersion});
  }
}

/// Iridescence Materials Extension
///
/// Specification: https://github.com/KhronosGroup/glTF/tree/master/extensions/2.0/Khronos/KHR_materials_iridescence
class _GLTFExporterMaterialsIridescenceExtension extends GLTFExporterPlugin {
  _GLTFExporterMaterialsIridescenceExtension(this.writer);

  final GLTFWriter writer;

  @override
  String get name => 'KHR_materials_iridescence';

  @override
  Future<void> writeMaterialAsync(Material material, Map<String, Object?> materialDef) async {
    if (material is! MeshPhysicalMaterial) {
      return;
    }

    if (material.iridescence == 0) {
      return;
    }

    final extensionDef = <String, Object?>{};

    extensionDef['iridescenceFactor'] = material.iridescence;

    final iridescenceMap = material.iridescenceMap;

    if (iridescenceMap != null) {
      extensionDef['iridescenceTexture'] = await _gltfExporterMapDef(writer, iridescenceMap);
    }

    extensionDef['iridescenceIor'] = material.iridescenceIOR;
    extensionDef['iridescenceThicknessMinimum'] = material.iridescenceThicknessMinimum;
    extensionDef['iridescenceThicknessMaximum'] = material.iridescenceThicknessMaximum;

    final iridescenceThicknessMap = material.iridescenceThicknessMap;

    if (iridescenceThicknessMap != null) {
      extensionDef['iridescenceThicknessTexture'] = await _gltfExporterMapDef(writer, iridescenceThicknessMap);
    }

    _gltfExporterWriteExtension(writer, name, materialDef, extensionDef);
  }
}

/// Transmission Materials Extension
///
/// Specification: https://github.com/KhronosGroup/glTF/tree/master/extensions/2.0/Khronos/KHR_materials_transmission
class _GLTFExporterMaterialsTransmissionExtension extends GLTFExporterPlugin {
  _GLTFExporterMaterialsTransmissionExtension(this.writer);

  final GLTFWriter writer;

  @override
  String get name => 'KHR_materials_transmission';

  @override
  Future<void> writeMaterialAsync(Material material, Map<String, Object?> materialDef) async {
    if (material is! MeshPhysicalMaterial) {
      return;
    }

    if (material.transmission == 0) {
      return;
    }

    final extensionDef = <String, Object?>{};

    extensionDef['transmissionFactor'] = material.transmission;

    final transmissionMap = material.transmissionMap;

    if (transmissionMap != null) {
      extensionDef['transmissionTexture'] = await _gltfExporterMapDef(writer, transmissionMap);
    }

    _gltfExporterWriteExtension(writer, name, materialDef, extensionDef);
  }
}

/// Materials Volume Extension
///
/// Specification: https://github.com/KhronosGroup/glTF/tree/master/extensions/2.0/Khronos/KHR_materials_volume
class _GLTFExporterMaterialsVolumeExtension extends GLTFExporterPlugin {
  _GLTFExporterMaterialsVolumeExtension(this.writer);

  final GLTFWriter writer;

  @override
  String get name => 'KHR_materials_volume';

  @override
  Future<void> writeMaterialAsync(Material material, Map<String, Object?> materialDef) async {
    if (material is! MeshPhysicalMaterial) {
      return;
    }

    if (material.transmission == 0) {
      return;
    }

    final extensionDef = <String, Object?>{};

    extensionDef['thicknessFactor'] = material.thickness;

    final thicknessMap = material.thicknessMap;

    if (thicknessMap != null) {
      extensionDef['thicknessTexture'] = await _gltfExporterMapDef(writer, thicknessMap);
    }

    if (material.attenuationDistance != double.infinity) {
      extensionDef['attenuationDistance'] = material.attenuationDistance;
    }

    extensionDef['attenuationColor'] = material.attenuationColor.toArray();

    _gltfExporterWriteExtension(writer, name, materialDef, extensionDef);
  }
}

/// Materials ior Extension
///
/// Specification: https://github.com/KhronosGroup/glTF/tree/master/extensions/2.0/Khronos/KHR_materials_ior
class _GLTFExporterMaterialsIorExtension extends GLTFExporterPlugin {
  _GLTFExporterMaterialsIorExtension(this.writer);

  final GLTFWriter writer;

  @override
  String get name => 'KHR_materials_ior';

  @override
  Future<void> writeMaterialAsync(Material material, Map<String, Object?> materialDef) async {
    if (material is! MeshPhysicalMaterial) {
      return;
    }

    if (material.ior == 1.5) {
      return;
    }

    _gltfExporterWriteExtension(writer, name, materialDef, {'ior': material.ior});
  }
}

/// Materials specular Extension
///
/// Specification: https://github.com/KhronosGroup/glTF/tree/master/extensions/2.0/Khronos/KHR_materials_specular
class _GLTFExporterMaterialsSpecularExtension extends GLTFExporterPlugin {
  _GLTFExporterMaterialsSpecularExtension(this.writer);

  final GLTFWriter writer;

  @override
  String get name => 'KHR_materials_specular';

  @override
  Future<void> writeMaterialAsync(Material material, Map<String, Object?> materialDef) async {
    if (material is! MeshPhysicalMaterial) {
      return;
    }

    final specularIntensityMap = material.specularIntensityMap;
    final specularColorMap = material.specularColorMap;

    // Nothing differs from glTF's defaults: the reference's single condition, one test at a time.
    if (material.specularIntensity == 1.0) {
      if (material.specularColor.equals(_gltfExporterDefaultSpecularColor)) {
        if (specularIntensityMap == null) {
          if (specularColorMap == null) {
            return;
          }
        }
      }
    }

    final extensionDef = <String, Object?>{};

    if (specularIntensityMap != null) {
      extensionDef['specularTexture'] = await _gltfExporterMapDef(writer, specularIntensityMap);
    }

    if (specularColorMap != null) {
      extensionDef['specularColorTexture'] = await _gltfExporterMapDef(writer, specularColorMap);
    }

    extensionDef['specularFactor'] = material.specularIntensity;
    extensionDef['specularColorFactor'] = material.specularColor.toArray();

    _gltfExporterWriteExtension(writer, name, materialDef, extensionDef);
  }
}

/// Sheen Materials Extension
///
/// Specification: https://github.com/KhronosGroup/glTF/tree/main/extensions/2.0/Khronos/KHR_materials_sheen
class _GLTFExporterMaterialsSheenExtension extends GLTFExporterPlugin {
  _GLTFExporterMaterialsSheenExtension(this.writer);

  final GLTFWriter writer;

  @override
  String get name => 'KHR_materials_sheen';

  @override
  Future<void> writeMaterialAsync(Material material, Map<String, Object?> materialDef) async {
    if (material is! MeshPhysicalMaterial) {
      return;
    }

    if (material.sheen == 0.0) {
      return;
    }

    final extensionDef = <String, Object?>{};

    final sheenRoughnessMap = material.sheenRoughnessMap;

    if (sheenRoughnessMap != null) {
      extensionDef['sheenRoughnessTexture'] = await _gltfExporterMapDef(writer, sheenRoughnessMap);
    }

    final sheenColorMap = material.sheenColorMap;

    if (sheenColorMap != null) {
      extensionDef['sheenColorTexture'] = await _gltfExporterMapDef(writer, sheenColorMap);
    }

    extensionDef['sheenRoughnessFactor'] = material.sheenRoughness;
    extensionDef['sheenColorFactor'] = material.sheenColor.toArray();

    _gltfExporterWriteExtension(writer, name, materialDef, extensionDef);
  }
}

/// Anisotropy Materials Extension
///
/// Specification: https://github.com/KhronosGroup/glTF/tree/main/extensions/2.0/Khronos/KHR_materials_anisotropy
class _GLTFExporterMaterialsAnisotropyExtension extends GLTFExporterPlugin {
  _GLTFExporterMaterialsAnisotropyExtension(this.writer);

  final GLTFWriter writer;

  @override
  String get name => 'KHR_materials_anisotropy';

  @override
  Future<void> writeMaterialAsync(Material material, Map<String, Object?> materialDef) async {
    if (material is! MeshPhysicalMaterial) {
      return;
    }

    if (material.anisotropy == 0.0) {
      return;
    }

    final extensionDef = <String, Object?>{};

    final anisotropyMap = material.anisotropyMap;

    if (anisotropyMap != null) {
      extensionDef['anisotropyTexture'] = await _gltfExporterMapDef(writer, anisotropyMap, channel: false);
    }

    extensionDef['anisotropyStrength'] = material.anisotropy;
    extensionDef['anisotropyRotation'] = material.anisotropyRotation;

    _gltfExporterWriteExtension(writer, name, materialDef, extensionDef);
  }
}

/// Materials Emissive Strength Extension
///
/// Specification: https://github.com/KhronosGroup/glTF/blob/5768b3ce0ef32bc39cdf1bef10b948586635ead3/extensions/2.0/Khronos/KHR_materials_emissive_strength/README.md
class _GLTFExporterMaterialsEmissiveStrengthExtension extends GLTFExporterPlugin {
  _GLTFExporterMaterialsEmissiveStrengthExtension(this.writer);

  final GLTFWriter writer;

  @override
  String get name => 'KHR_materials_emissive_strength';

  @override
  Future<void> writeMaterialAsync(Material material, Map<String, Object?> materialDef) async {
    if (material is! MeshStandardMaterial) {
      return;
    }

    if (material.emissiveIntensity == 1.0) {
      return;
    }

    _gltfExporterWriteExtension(writer, name, materialDef, {'emissiveStrength': material.emissiveIntensity});
  }
}

/// Materials bump Extension
///
/// Specification: https://github.com/KhronosGroup/glTF/tree/main/extensions/2.0/Vendor/EXT_materials_bump
class _GLTFExporterMaterialsBumpExtension extends GLTFExporterPlugin {
  _GLTFExporterMaterialsBumpExtension(this.writer);

  final GLTFWriter writer;

  @override
  String get name => 'EXT_materials_bump';

  @override
  Future<void> writeMaterialAsync(Material material, Map<String, Object?> materialDef) async {
    if (material is! MeshStandardMaterial) {
      return;
    }

    final bumpMap = material.bumpMap;

    // Nothing differs from glTF's defaults: the reference's single condition, one test at a time.
    if (material.bumpScale == 1) {
      if (bumpMap == null) {
        return;
      }
    }

    final extensionDef = <String, Object?>{};

    if (bumpMap != null) {
      extensionDef['bumpTexture'] = await _gltfExporterMapDef(writer, bumpMap);
    }

    extensionDef['bumpFactor'] = material.bumpScale;

    _gltfExporterWriteExtension(writer, name, materialDef, extensionDef);
  }
}

/// GPU Instancing Extension
///
/// Specification: https://github.com/KhronosGroup/glTF/tree/master/extensions/2.0/Vendor/EXT_mesh_gpu_instancing
class _GLTFExporterMeshGpuInstancing extends GLTFExporterPlugin {
  _GLTFExporterMeshGpuInstancing(this.writer);

  final GLTFWriter writer;

  @override
  String get name => 'EXT_mesh_gpu_instancing';

  @override
  void writeNode(Object3D object, Map<String, Object?> nodeDef) {
    if (object is! InstancedMesh) {
      return;
    }

    final mesh = object;

    final translationAttr = Float32List(mesh.count * 3);
    final rotationAttr = Float32List(mesh.count * 4);
    final scaleAttr = Float32List(mesh.count * 3);

    final matrix = Matrix4();
    final position = Vector3();
    final quaternion = Quaternion();
    final scale = Vector3();

    for (var i = 0; i < mesh.count; i++) {
      mesh.getMatrixAt(i, matrix);
      matrix.decompose(position, quaternion, scale);

      position.toArray(translationAttr, i * 3);
      quaternion.toArray(rotationAttr, i * 4);
      scale.toArray(scaleAttr, i * 3);
    }

    final attributes = <String, Object?>{
      'TRANSLATION': writer.processAccessor(BufferAttribute(translationAttr, 3)),
      'ROTATION': writer.processAccessor(BufferAttribute(rotationAttr, 4)),
      'SCALE': writer.processAccessor(BufferAttribute(scaleAttr, 3)),
    };

    final instanceColor = mesh.instanceColor;

    if (instanceColor != null) {
      attributes['_COLOR_0'] = writer.processAccessor(instanceColor);
    }

    final extensions = (nodeDef['extensions'] ??= <String, Object?>{}) as Map<String, Object?>;
    extensions[name] = <String, Object?>{'attributes': attributes};
    writer.extensionsUsed[name] = true;
    writer.extensionsRequired[name] = true;
  }
}

/// Static utility functions of the [GLTFExporter]: the reference's `GLTFExporter.Utils`.
abstract final class GLTFExporterUtils {
  /// Inserts a keyframe into [track] at [time] (within 1 ms of an existing one, that one is used), its value
  /// interpolated; returns the keyframe's index.
  static int insertKeyframe(KeyframeTrack track, double time) {
    const tolerance = 0.001; // 1ms
    final valueSize = track.getValueSize().toInt();

    final times = Float32List(track.times.length + 1);
    final values = Float32List(track.values.length + valueSize);
    final interpolant = track.createInterpolant(Float32List(valueSize));

    // The values of the track as numbers.
    List<double> numbers(List<Object?> list) => [for (final value in list) (value! as num).toDouble()];

    List<double> evaluate(double t) => numbers(interpolant.evaluate(t));

    final trackTimes = track.times;
    final trackValues = numbers(track.values);
    int? index;

    if (trackTimes.isEmpty) {
      times[0] = time;

      for (var i = 0; i < valueSize; i++) {
        values[i] = 0;
      }

      index = 0;
    } else if (time < trackTimes[0]) {
      if ((trackTimes[0] - time).abs() < tolerance) {
        return 0;
      }

      times[0] = time;
      times.setAll(1, trackTimes);

      values.setAll(0, evaluate(time));
      values.setAll(valueSize, trackValues);

      index = 0;
    } else if (time > trackTimes[trackTimes.length - 1]) {
      if ((trackTimes[trackTimes.length - 1] - time).abs() < tolerance) {
        return trackTimes.length - 1;
      }

      times[times.length - 1] = time;
      times.setAll(0, trackTimes);

      values.setAll(0, trackValues);
      values.setAll(trackValues.length, evaluate(time));

      index = times.length - 1;
    } else {
      for (var i = 0; i < trackTimes.length; i++) {
        if ((trackTimes[i] - time).abs() < tolerance) {
          return i;
        }

        if (trackTimes[i] < time && i + 1 < trackTimes.length && trackTimes[i + 1] > time) {
          times.setAll(0, trackTimes.sublist(0, i + 1));
          times[i + 1] = time;
          times.setAll(i + 2, trackTimes.sublist(i + 1));

          values.setAll(0, trackValues.sublist(0, (i + 1) * valueSize));
          values.setAll((i + 1) * valueSize, evaluate(time));
          values.setAll((i + 2) * valueSize, trackValues.sublist((i + 1) * valueSize));

          index = i + 1;

          break;
        }
      }
    }

    track.times = times;
    track.values = values;

    return index!;
  }

  /// Merges the tracks of [clip] that animate single morph targets of one object into one track per object, as glTF
  /// animates all of an object's weights together; [root] is the object the clip animates. Returns [clip].
  static AnimationClip mergeMorphTargetTracks(AnimationClip clip, Object3D root) {
    final tracks = <KeyframeTrack>[];
    final mergedTracks = <String, KeyframeTrack>{};
    final sourceTracks = clip.tracks;

    for (var i = 0; i < sourceTracks.length; ++i) {
      var sourceTrack = sourceTracks[i];
      final sourceTrackBinding = PropertyBinding.parseTrackName(sourceTrack.name);
      final sourceTrackNode = PropertyBinding.findNode(root, sourceTrackBinding['nodeName']);

      if (sourceTrackBinding['propertyName'] != 'morphTargetInfluences' ||
          sourceTrackBinding['propertyIndex'] == null) {
        // Tracks that don't affect morph targets, or that affect all morph targets together, can be left as-is.
        tracks.add(sourceTrack);
        continue;
      }

      final interpolation = sourceTrack.getInterpolation();

      if (interpolation != InterpolateDiscrete && interpolation != InterpolateLinear) {
        if (_gltfCubicSplineFactories[sourceTrack.interpolantFactory!] == true) {
          // This should never happen, because glTF morph target animations
          // affect all targets already.
          throw EntError('ENT.GLTFExporter: Cannot merge tracks with glTF CUBICSPLINE interpolation.');
        }

        warn('GLTFExporter: Morph target interpolation mode not yet supported. Using LINEAR instead.');

        sourceTrack = sourceTrack.clone();
        sourceTrack.setInterpolation(InterpolateLinear);
      }

      final node = sourceTrackNode! as Object3D;
      final targetCount = (node['morphTargetInfluences']! as List).length;
      final targetIndex = (node['morphTargetDictionary']! as Map<String, int>)[sourceTrackBinding['propertyIndex']];

      if (targetIndex == null) {
        throw EntError('ENT.GLTFExporter: Morph target name not found: ${sourceTrackBinding['propertyIndex']}');
      }

      KeyframeTrack mergedTrack;

      // If this is the first time we've seen this object, create a new
      // track to store merged keyframe data for each morph target.
      if (mergedTracks[node.uuid] == null) {
        mergedTrack = sourceTrack.clone();

        final values = Float32List(targetCount * mergedTrack.times.length);

        for (var j = 0; j < mergedTrack.times.length; j++) {
          values[j * targetCount + targetIndex] = (mergedTrack.values[j]! as num).toDouble();
        }

        // We need to take into consideration the intended target node
        // of our original un-merged morphTarget animation.
        mergedTrack.name = '${sourceTrackBinding['nodeName'] ?? ''}.morphTargetInfluences';
        mergedTrack.values = values;

        mergedTracks[node.uuid] = mergedTrack;
        tracks.add(mergedTrack);
        continue;
      }

      final sourceInterpolant = sourceTrack.createInterpolant(Float32List(1));

      mergedTrack = mergedTracks[node.uuid]!;

      // For every existing keyframe of the merged track, write a (possibly
      // interpolated) value from the source track.
      for (var j = 0; j < mergedTrack.times.length; j++) {
        mergedTrack.values[j * targetCount + targetIndex] = (sourceInterpolant.evaluate(mergedTrack.times[j])[0] as num)
            .toDouble();
      }

      // For every existing keyframe of the source track, write a (possibly
      // new) keyframe to the merged track. Values from the previous loop may
      // be written again, but keyframes are de-duplicated.
      for (var j = 0; j < sourceTrack.times.length; j++) {
        final keyframeIndex = insertKeyframe(mergedTrack, sourceTrack.times[j]);
        mergedTrack.values[keyframeIndex * targetCount + targetIndex] = sourceTrack.values[j];
      }
    }

    clip.tracks = tracks;

    return clip;
  }

  /// A copy of [srcAttribute] whose array is a new typed array of [type] (`'Uint16Array'`, `'Float32Array'`, ...,
  /// exception E-ARRAYTYPE), with the same values.
  static BufferAttribute toTypedBufferAttribute(BufferAttributeLike srcAttribute, String type) {
    final length = srcAttribute.count * srcAttribute.itemSize;
    final List<num> array = switch (type) {
      'Int8Array' => Int8List(length),
      'Uint8Array' => Uint8List(length),
      'Int16Array' => Int16List(length),
      'Uint16Array' => Uint16List(length),
      'Int32Array' => Int32List(length),
      'Uint32Array' => Uint32List(length),
      'Float32Array' => Float32List(length),
      'Float64Array' => Float64List(length),
      _ => throw ArgumentError.value(type, 'type', 'not a typed array'),
    };
    final dstAttribute = BufferAttribute(array, srcAttribute.itemSize, false);

    if (!srcAttribute.normalized && !srcAttribute.isInterleavedBufferAttribute) {
      for (var i = 0; i < length; i++) {
        _typedArraySet(dstAttribute.array, i, srcAttribute.array[i]);
      }

      return dstAttribute;
    }

    for (var i = 0, il = srcAttribute.count; i < il; i++) {
      for (var j = 0; j < srcAttribute.itemSize; j++) {
        dstAttribute.setComponent(i, j, srcAttribute.getComponent(i, j));
      }
    }

    return dstAttribute;
  }
}
