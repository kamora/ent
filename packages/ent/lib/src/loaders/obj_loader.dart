part of '../../ent.dart';

// o object_name | g group_name
final _objLoaderObject = RegExp(r'^[og]\s*(.+)?');

// mtllib file_reference
final _objLoaderMaterialLibrary = RegExp(r'^mtllib ');

// usemtl material_name
final _objLoaderMaterialUse = RegExp(r'^usemtl ');

// usemap map_name
final _objLoaderMapUse = RegExp(r'^usemap ');
final _objLoaderSeparator = RegExp(r'\s+');

// The leading number `parseFloat` reads, and the leading integer `parseInt` reads.
final _objLoaderFloat = RegExp(r'^[+-]?(Infinity|(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?)');
final _objLoaderInt = RegExp(r'^\s*([+-]?\d+)');

final _objLoaderVA = Vector3();
final _objLoaderVB = Vector3();
final _objLoaderVC = Vector3();

final _objLoaderAB = Vector3();
final _objLoaderCB = Vector3();

final _objLoaderColor = Color();

/// `parseFloat( value )`: the leading number of [value], NaN for none or for a missing value.
double _objLoaderParseFloat(String? value) {
  if (value == null) {
    return double.nan;
  }

  final match = _objLoaderFloat.firstMatch(value.trimLeft());

  if (match == null) {
    return double.nan;
  }

  final text = match[0]!;

  if (text.endsWith('Infinity')) {
    return text.startsWith('-') ? double.negativeInfinity : double.infinity;
  }

  return double.parse(text);
}

/// `parseInt( value, 10 )`: the leading integer of [value], `null` for NaN.
int? _objLoaderParseInt(String? value) {
  if (value == null) {
    return null;
  }

  final match = _objLoaderInt.firstMatch(value);

  if (match == null) {
    return null;
  }

  return int.parse(match[1]!);
}

/// `list[ index ]` read as a number: NaN where the reference reads `undefined`, for a NaN index, one out of range or
/// a placeholder.
double _objLoaderAt(List<double?> list, int? index) {
  if (index == null) {
    return double.nan;
  }

  if (index < 0) {
    return double.nan;
  }

  if (index >= list.length) {
    return double.nan;
  }

  return list[index] ?? double.nan;
}

/// `list[ index ]` of a split line: `undefined` (`null`) past its end.
String? _objLoaderPart(List<String> list, int index) {
  if (index >= list.length) {
    return null;
  }

  return list[index];
}

// A material a usemtl line starts: the range of the object's faces that use it, as a geometry group.
class _OBJMaterial {
  _OBJMaterial({this.index = 0, this.name = '', this.mtllib = '', this.smooth = true, this.groupStart = 0});

  int index;
  String name;
  String mtllib;
  bool smooth;
  int groupStart;
  var groupEnd = -1;
  var groupCount = -1;
  var inherited = false;

  _OBJMaterial clone([int? index]) {
    return _OBJMaterial(index: index ?? this.index, name: name, mtllib: mtllib, smooth: smooth);
  }
}

// The vertices, normals, colors and uvs of an object's faces, lines or points, three or two numbers each.
class _OBJGeometry {
  final vertices = <double>[];
  final normals = <double>[];
  final colors = <double>[];
  final uvs = <double>[];
  var hasUVIndices = false;

  /// `Line` or `Points` once a line or point statement adds to it, empty for faces.
  var type = '';
}

// An object an o or g line starts, with its geometry and the materials its faces use.
class _OBJObject {
  _OBJObject(this.name, this.fromDeclaration);

  String name;
  bool fromDeclaration;
  final geometry = _OBJGeometry();
  final materials = <_OBJMaterial>[];
  var smooth = true;

  _OBJMaterial startMaterial(String name, List<String> libraries) {
    final previous = finalize(false);

    // New usemtl declaration overwrites an inherited material, except if faces were declared
    // after the material, then it must be preserved for proper MultiMaterial continuation.
    if (previous != null && (previous.inherited || previous.groupCount <= 0)) {
      materials.removeAt(previous.index);
    }

    final material = _OBJMaterial(
      index: materials.length,
      name: name,
      mtllib: libraries.isNotEmpty ? libraries.last : '',
      smooth: previous != null ? previous.smooth : smooth,
      groupStart: previous != null ? previous.groupEnd : 0,
    );

    materials.add(material);

    return material;
  }

  _OBJMaterial? currentMaterial() {
    if (materials.isNotEmpty) {
      return materials.last;
    }

    return null;
  }

  _OBJMaterial? finalize(bool end) {
    final lastMultiMaterial = currentMaterial();

    if (lastMultiMaterial != null && lastMultiMaterial.groupEnd == -1) {
      lastMultiMaterial
        ..groupEnd = geometry.vertices.length ~/ 3
        ..groupCount = lastMultiMaterial.groupEnd - lastMultiMaterial.groupStart
        ..inherited = false;
    }

    // Ignore objects tail materials if no face declarations followed them before a new o/g started.
    if (end && materials.length > 1) {
      for (var mi = materials.length - 1; mi >= 0; mi--) {
        if (materials[mi].groupCount <= 0) {
          materials.removeAt(mi);
        }
      }
    }

    // Guarantee at least one empty material, this makes the creation later more straight forward.
    if (end && materials.isEmpty) {
      materials.add(_OBJMaterial(smooth: smooth));
    }

    return lastMultiMaterial;
  }
}

// What the parser has read so far: every vertex, normal, color and uv of the file, and the objects it builds.
class _OBJParserState {
  _OBJParserState() {
    startObject('', false);
  }

  final objects = <_OBJObject>[];
  _OBJObject? object;

  final vertices = <double>[];
  final normals = <double>[];

  /// The vertices' colors, `null` placeholders for a vertex without one so color and vertex indices match.
  final colors = <double?>[];
  final uvs = <double>[];

  final materials = <String, Material>{};
  final materialLibraries = <String>[];

  _OBJObject get _object => object!;

  void startObject(String name, [bool fromDeclaration = true]) {
    final current = object;

    // If the current object (initial from reset) is not from a g/o declaration in the parsed
    // file. We need to use it for the first parsed g/o to keep things in sync.
    if (current != null && !current.fromDeclaration) {
      current
        ..name = name
        ..fromDeclaration = fromDeclaration;
      return;
    }

    final previousMaterial = current?.currentMaterial();
    current?.finalize(true);

    final next = _OBJObject(name, fromDeclaration);
    object = next;

    // Inherit previous objects material.
    // Spec tells us that a declared material must be set to all objects until a new material is declared.
    // If a usemtl declaration is encountered while this new object is being parsed, it will
    // overwrite the inherited material. Exception being that there was already face declarations
    // to the inherited material, then it will be preserved for proper MultiMaterial continuation.
    if (previousMaterial != null && previousMaterial.name.isNotEmpty) {
      next.materials.add(previousMaterial.clone(0)..inherited = true);
    }

    objects.add(next);
  }

  void finalize() {
    object?.finalize(true);
  }

  int? parseVertexIndex(String? value, int len) {
    final index = _objLoaderParseInt(value);

    if (index == null) {
      return null;
    }

    return (index >= 0 ? index - 1 : index + len ~/ 3) * 3;
  }

  int? parseNormalIndex(String? value, int len) => parseVertexIndex(value, len);

  int? parseUVIndex(String? value, int len) {
    final index = _objLoaderParseInt(value);

    if (index == null) {
      return null;
    }

    return (index >= 0 ? index - 1 : index + len ~/ 2) * 2;
  }

  void _push(List<double> dst, List<double?> src, int? a, int count) {
    for (var i = 0; i < count; i++) {
      dst.add(_objLoaderAt(src, a == null ? null : a + i));
    }
  }

  void addVertex(int? a, int? b, int? c) {
    final dst = _object.geometry.vertices;
    _push(dst, vertices, a, 3);
    _push(dst, vertices, b, 3);
    _push(dst, vertices, c, 3);
  }

  void addVertexPoint(int? a) => _push(_object.geometry.vertices, vertices, a, 3);

  void addVertexLine(int? a) => _push(_object.geometry.vertices, vertices, a, 3);

  void addNormal(int? a, int? b, int? c) {
    final dst = _object.geometry.normals;
    _push(dst, normals, a, 3);
    _push(dst, normals, b, 3);
    _push(dst, normals, c, 3);
  }

  void addFaceNormal(int? a, int? b, int? c) {
    _objLoaderVA.set(
      _objLoaderAt(vertices, a),
      _objLoaderAt(vertices, a == null ? null : a + 1),
      _objLoaderAt(vertices, a == null ? null : a + 2),
    );
    _objLoaderVB.set(
      _objLoaderAt(vertices, b),
      _objLoaderAt(vertices, b == null ? null : b + 1),
      _objLoaderAt(vertices, b == null ? null : b + 2),
    );
    _objLoaderVC.set(
      _objLoaderAt(vertices, c),
      _objLoaderAt(vertices, c == null ? null : c + 1),
      _objLoaderAt(vertices, c == null ? null : c + 2),
    );

    _objLoaderCB.subVectors(_objLoaderVC, _objLoaderVB);
    _objLoaderAB.subVectors(_objLoaderVA, _objLoaderVB);
    _objLoaderCB
      ..cross(_objLoaderAB)
      ..normalize();

    final dst = _object.geometry.normals;

    for (var i = 0; i < 3; i++) {
      dst.addAll([_objLoaderCB.x, _objLoaderCB.y, _objLoaderCB.z]);
    }
  }

  // A vertex's color when it has one; a vertex without leaves no entry, as the reference skips `undefined`.
  void _color(int? a) {
    if (a == null) {
      return;
    }

    if (a < 0) {
      return;
    }

    if (a >= colors.length) {
      return;
    }

    if (colors[a] == null) {
      return;
    }

    _push(_object.geometry.colors, colors, a, 3);
  }

  void addColor(int? a, [int? b, int? c, bool face = true]) {
    _color(a);

    if (!face) {
      return;
    }

    _color(b);
    _color(c);
  }

  void addUV(int? a, int? b, int? c) {
    final dst = _object.geometry.uvs;
    _push(dst, uvs, a, 2);
    _push(dst, uvs, b, 2);
    _push(dst, uvs, c, 2);
  }

  void addDefaultUV() {
    _object.geometry.uvs.addAll(const [0, 0, 0, 0, 0, 0]);
  }

  void addUVLine(int? a) => _push(_object.geometry.uvs, uvs, a, 2);

  void addFace(
    String? a,
    String? b,
    String? c,
    String? ua,
    String? ub,
    String? uc,
    String? na,
    String? nb,
    String? nc,
  ) {
    final vLen = vertices.length;

    var ia = parseVertexIndex(a, vLen);
    var ib = parseVertexIndex(b, vLen);
    var ic = parseVertexIndex(c, vLen);

    addVertex(ia, ib, ic);
    addColor(ia, ib, ic);

    // normals

    if (na != null && na != '') {
      final nLen = normals.length;

      ia = parseNormalIndex(na, nLen);
      ib = parseNormalIndex(nb, nLen);
      ic = parseNormalIndex(nc, nLen);

      addNormal(ia, ib, ic);
    } else {
      addFaceNormal(ia, ib, ic);
    }

    // uvs

    if (ua != null && ua != '') {
      final uvLen = uvs.length;

      ia = parseUVIndex(ua, uvLen);
      ib = parseUVIndex(ub, uvLen);
      ic = parseUVIndex(uc, uvLen);

      addUV(ia, ib, ic);

      _object.geometry.hasUVIndices = true;
    } else {
      // add placeholder values (for inconsistent face definitions)

      addDefaultUV();
    }
  }

  void addPointGeometry(List<String> points) {
    _object.geometry.type = 'Points';

    final vLen = vertices.length;

    for (final point in points) {
      final index = parseVertexIndex(point, vLen);

      addVertexPoint(index);
      addColor(index, null, null, false);
    }
  }

  void addLineGeometry(List<String> lineVertices, List<String> lineUVs) {
    _object.geometry.type = 'Line';

    final vLen = vertices.length;
    final uvLen = uvs.length;

    // a line statement defines a polyline, so convert it to pairs of vertices for line segments

    for (var vi = 0; vi < lineVertices.length - 1; vi++) {
      addVertexLine(parseVertexIndex(lineVertices[vi], vLen));
      addVertexLine(parseVertexIndex(lineVertices[vi + 1], vLen));
    }

    for (var uvi = 0; uvi < lineUVs.length - 1; uvi++) {
      addUVLine(parseUVIndex(lineUVs[uvi], uvLen));
      addUVLine(parseUVIndex(lineUVs[uvi + 1], uvLen));
    }
  }
}

/// What [OBJLoader.parse] returns: a group of the file's meshes, lines and points, with the material libraries its
/// `mtllib` lines name.
class OBJGroup extends Group {
  OBJGroup._();

  /// The files of the `mtllib` lines, in order, which an MTL loader can read for the materials.
  List<String> materialLibraries = [];
}

/// A loader for the OBJ format.
///
/// The [OBJ format](https://en.wikipedia.org/wiki/Wavefront_.obj_file) is a simple data-format that represents 3D
/// geometry in a human readable format as the position of each vertex, the UV position of each texture coordinate
/// vertex, vertex normals, and the faces that make each polygon defined as a list of vertices, and texture vertices.
///
/// ```dart
/// final loader = OBJLoader();
/// final object = await loader.loadAsync('models/monster.obj');
/// scene.add(object);
/// ```
class OBJLoader extends Loader<OBJGroup> {
  /// Constructs a new OBJ loader.
  OBJLoader([super.manager]);

  /// Starts loading from the given URL and passes the loaded OBJ asset to the [onLoad] callback.
  @override
  void load(
    covariant String url, [
    void Function(OBJGroup group)? onLoad,
    LoaderProgressCallback? onProgress,
    LoaderErrorCallback? onError,
  ]) {
    final loader = FileLoader(manager)
      ..setPriority(priority)
      ..setCache(cache)
      ..setPath(path)
      ..setRequestHeader(requestHeader)
      ..setWithCredentials(withCredentials);

    loader.load(
      url,
      (text) {
        try {
          onLoad!(parse(text! as String));
        } catch (e) {
          if (onError != null) {
            onError(e);
          } else {
            error(e);
          }

          manager.itemError(url);
        }
      },
      onProgress,
      onError,
    );
  }

  /// Parses the given OBJ data and returns the resulting group.
  @override
  OBJGroup parse(covariant String text) {
    final state = _OBJParserState();

    if (text.contains('\r\n')) {
      // This is faster than String.split with regex that splits on both
      text = text.replaceAll('\r\n', '\n');
    }

    if (text.contains('\\\n')) {
      // join lines separated by a line continuation character (\)
      text = text.replaceAll('\\\n', '');
    }

    final lines = text.split('\n');

    for (final raw in lines) {
      final line = raw.trimLeft();

      if (line.isEmpty) {
        continue;
      }

      final lineFirstChar = line[0];

      // skip comments
      if (lineFirstChar == '#') {
        continue;
      }

      if (lineFirstChar == 'v') {
        final data = line.split(_objLoaderSeparator);

        switch (data[0]) {
          case 'v':
            state.vertices.addAll([
              _objLoaderParseFloat(_objLoaderPart(data, 1)),
              _objLoaderParseFloat(_objLoaderPart(data, 2)),
              _objLoaderParseFloat(_objLoaderPart(data, 3)),
            ]);

            if (data.length >= 7) {
              _objLoaderColor.setRGB(
                _objLoaderParseFloat(data[4]),
                _objLoaderParseFloat(data[5]),
                _objLoaderParseFloat(data[6]),
                SRGBColorSpace,
              );

              state.colors.addAll([_objLoaderColor.r, _objLoaderColor.g, _objLoaderColor.b]);
            } else {
              // if no colors are defined, add placeholders so color and vertex indices match

              state.colors.addAll([null, null, null]);
            }
          case 'vn':
            state.normals.addAll([
              _objLoaderParseFloat(_objLoaderPart(data, 1)),
              _objLoaderParseFloat(_objLoaderPart(data, 2)),
              _objLoaderParseFloat(_objLoaderPart(data, 3)),
            ]);
          case 'vt':
            state.uvs.addAll([
              _objLoaderParseFloat(_objLoaderPart(data, 1)),
              _objLoaderParseFloat(_objLoaderPart(data, 2)),
            ]);
        }
      } else if (lineFirstChar == 'f') {
        final lineData = line.substring(1).trim();
        final vertexData = lineData.split(_objLoaderSeparator);
        final faceVertices = <List<String>>[];

        // Parse the face vertex data into an easy to work with format

        for (final vertex in vertexData) {
          if (vertex.isNotEmpty) {
            faceVertices.add(vertex.split('/'));
          }
        }

        // Draw an edge between the first vertex and all subsequent vertices to form an n-gon

        for (var j = 1; j < faceVertices.length - 1; j++) {
          final v1 = faceVertices[0];
          final v2 = faceVertices[j];
          final v3 = faceVertices[j + 1];

          state.addFace(
            v1[0],
            v2[0],
            v3[0],
            _objLoaderPart(v1, 1),
            _objLoaderPart(v2, 1),
            _objLoaderPart(v3, 1),
            _objLoaderPart(v1, 2),
            _objLoaderPart(v2, 2),
            _objLoaderPart(v3, 2),
          );
        }
      } else if (lineFirstChar == 'l') {
        final lineParts = line.substring(1).trim().split(_objLoaderSeparator);
        var lineVertices = <String>[];
        final lineUVs = <String>[];

        if (!line.contains('/')) {
          lineVertices = lineParts;
        } else {
          for (final part in lineParts) {
            final parts = part.split('/');

            if (parts[0] != '') {
              lineVertices.add(parts[0]);
            }

            final uv = _objLoaderPart(parts, 1);

            if (uv != '') {
              lineUVs.add(uv ?? '');
            }
          }
        }

        state.addLineGeometry(lineVertices, lineUVs);
      } else if (lineFirstChar == 'p') {
        final lineData = line.substring(1).trim();
        final pointData = lineData.split(_objLoaderSeparator);

        state.addPointGeometry(pointData);
      } else if (_objLoaderObject.firstMatch(line) case final result?) {
        // o object_name
        // or
        // g group_name

        state.startObject(result[0]!.substring(1).trim());
      } else if (_objLoaderMaterialUse.hasMatch(line)) {
        // material

        state._object.startMaterial(line.substring(7).trim(), state.materialLibraries);
      } else if (_objLoaderMaterialLibrary.hasMatch(line)) {
        // mtl file

        state.materialLibraries.add(line.substring(7).trim());
      } else if (_objLoaderMapUse.hasMatch(line)) {
        // the line is parsed but ignored since the loader assumes textures are defined MTL files
        // (according to https://www.okino.com/conv/imp_wave.htm, 'usemap' is the old-style Wavefront texture reference method)

        warn('OBJLoader: Rendering identifier "usemap" not supported. Textures must be defined in MTL files.');
      } else if (lineFirstChar == 's') {
        final result = line.split(' ');

        // smooth shading

        // http://paulbourke.net/dataformats/obj/, chapter "Grouping", syntax of "s group_number": "group_number is the
        // smoothing group number. To turn off smoothing groups, use a value of 0 or off. Polygonal elements use group
        // numbers to put elements in different smoothing groups. For free-form surfaces, smoothing groups are either
        // turned on or off; there is no difference between values greater than 0."
        if (result.length > 1) {
          final value = result[1].trim().toLowerCase();
          state._object.smooth = value != '0' && value != 'off';
        } else {
          // ZBrush can produce bare "s" lines.
          state._object.smooth = true;
        }

        state._object.currentMaterial()?.smooth = state._object.smooth;
      } else {
        // Handle null terminated files without exception
        if (line == '\x00') {
          continue;
        }

        warn('OBJLoader: Unexpected line: "$line"');
      }
    }

    state.finalize();

    final container = OBJGroup._()..materialLibraries = List.of(state.materialLibraries);

    final hasPrimitives = !(state.objects.length == 1 && state.objects[0].geometry.vertices.isEmpty);

    if (hasPrimitives) {
      for (final object in state.objects) {
        final geometry = object.geometry;
        final materials = object.materials;
        final isLine = geometry.type == 'Line';
        final isPoints = geometry.type == 'Points';
        var hasVertexColors = false;

        // Skip o/g line declarations that did not follow with any faces
        if (geometry.vertices.isEmpty) {
          continue;
        }

        final buffergeometry = BufferGeometry()..setAttribute('position', Float32BufferAttribute(geometry.vertices, 3));

        if (geometry.normals.isNotEmpty) {
          buffergeometry.setAttribute('normal', Float32BufferAttribute(geometry.normals, 3));
        }

        if (geometry.colors.isNotEmpty) {
          hasVertexColors = true;
          buffergeometry.setAttribute('color', Float32BufferAttribute(geometry.colors, 3));
        }

        if (geometry.hasUVIndices) {
          buffergeometry.setAttribute('uv', Float32BufferAttribute(geometry.uvs, 2));
        }

        // Create materials

        final createdMaterials = <Material>[];

        for (final sourceMaterial in materials) {
          final materialHash = '${sourceMaterial.name}_${sourceMaterial.smooth}_$hasVertexColors';
          var material = state.materials[materialHash];

          if (material == null) {
            if (isLine) {
              material = LineBasicMaterial();
            } else if (isPoints) {
              material = PointsMaterial({'size': 1, 'sizeAttenuation': false});
            } else {
              material = MeshPhongMaterial()..flatShading = !sourceMaterial.smooth;
            }

            material
              ..name = sourceMaterial.name
              ..vertexColors = hasVertexColors;

            state.materials[materialHash] = material;
          }

          createdMaterials.add(material);
        }

        // Create mesh

        final Object3D mesh;

        if (createdMaterials.length > 1) {
          for (final (mi, sourceMaterial) in materials.indexed) {
            buffergeometry.addGroup(sourceMaterial.groupStart, sourceMaterial.groupCount, mi);
          }

          if (isLine) {
            mesh = LineSegments(buffergeometry, createdMaterials);
          } else if (isPoints) {
            mesh = Points(buffergeometry, createdMaterials);
          } else {
            mesh = Mesh(buffergeometry, createdMaterials);
          }
        } else {
          if (isLine) {
            mesh = LineSegments(buffergeometry, createdMaterials[0]);
          } else if (isPoints) {
            mesh = Points(buffergeometry, createdMaterials[0]);
          } else {
            mesh = Mesh(buffergeometry, createdMaterials[0]);
          }
        }

        mesh.name = object.name;

        container.add(mesh);
      }
    } else {
      // if there is only the default parser state object with no geometry data, interpret data as point cloud

      if (state.vertices.isNotEmpty) {
        final material = PointsMaterial({'size': 1, 'sizeAttenuation': false});

        final buffergeometry = BufferGeometry()..setAttribute('position', Float32BufferAttribute(state.vertices, 3));

        if (state.colors.isNotEmpty && state.colors[0] != null) {
          buffergeometry.setAttribute(
            'color',
            Float32BufferAttribute([for (final value in state.colors) value ?? double.nan], 3),
          );
          material.vertexColors = true;
        }

        container.add(Points(buffergeometry, material));
      }
    }

    return container;
  }
}
