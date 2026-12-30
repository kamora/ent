import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:ent/ent.dart';

// Parses the OBJ files of fixtures/obj/ (tool/reference/js/obj_files.mjs) with the Dart OBJLoader and compares what it
// returns with fixtures/values/obj_loader.json, the reference OBJLoader parsing the same files in Node (`node
// tool/reference/js/obj_loader.mjs`): the material libraries; each child's kind, name, attributes, groups and
// materials, a material shared between children numbered once; and the warnings, without the engine name that
// starts them. Everything matches exactly: attributes as float32 values, NaN where the reference reads undefined.
// The one expected difference is E-OBJLOADER's: the reference also sets flatShading on line and points materials,
// where Ent's have no such property, so those compare to null.

final _prefix = RegExp(r'^[A-Z]+\.');

// A reference number (JSON number or "NaN"), as the codec writes it.
double _number(Object? value) {
  return switch (value) {
    'NaN' => double.nan,
    'Infinity' => double.infinity,
    '-Infinity' => double.negativeInfinity,
    '-0' => -0.0,
    num n => n.toDouble(),
    _ => throw StateError('not a number: $value'),
  };
}

// A number as the reference script writes it, so NaN compares equal and the sign of a zero counts.
Object _encode(double value) {
  if (value.isNaN) {
    return 'NaN';
  }

  if (value == 0 && value.isNegative) {
    return '-0';
  }

  return value;
}

// The children of [group] as the reference script writes them, its materials numbered by first appearance.
List<Object?> describe(OBJGroup group) {
  final seen = <Material>[];

  Map<String, Object?> material(Material m) {
    if (!seen.contains(m)) {
      seen.add(m);
    }

    return {
      'id': seen.indexOf(m),
      'type': m.type,
      'name': m.name,
      'flatShading': m is MeshPhongMaterial ? m.flatShading : null,
      'vertexColors': m.vertexColors,
      if (m is PointsMaterial) 'size': m.size,
      if (m is PointsMaterial) 'sizeAttenuation': m.sizeAttenuation,
    };
  }

  return [
    for (final child in group.children)
      {
        'type': child.type,
        'name': child.name,
        'attributes': {
          for (final MapEntry(key: name, value: attribute) in _geometry(child).attributes.entries)
            name: {
              'itemSize': (attribute as BufferAttribute).itemSize,
              'array': [for (final value in attribute.array) _encode(value.toDouble())],
            },
        },
        'groups': [
          for (final g in _geometry(child).groups) [g.start, g.count, g.materialIndex],
        ],
        'materials': [for (final m in _materials(child)) material(m)],
        'multiple': _material(child) is List,
      },
  ];
}

BufferGeometry _geometry(Object3D object) {
  return switch (object) {
    Mesh() => object.geometry,
    Points() => object.geometry,
    Line() => object.geometry,
    _ => throw StateError('no geometry: ${object.type}'),
  };
}

Object? _material(Object3D object) {
  return switch (object) {
    Mesh() => object.material,
    Points() => object.material,
    Line() => object.material,
    _ => null,
  };
}

List<Material> _materials(Object3D object) {
  final material = _material(object);
  return material is List ? material.cast<Material>() : [material! as Material];
}

// The reference's values with its numbers decoded and encoded again as [describe] writes them, so integers in the
// JSON (1) and doubles from Dart (1.0) compare equal.
Object? _normalize(Object? value, [String? key]) {
  if (value is Map) {
    return <String, Object?>{for (final MapEntry(:key, :value) in value.entries) key as String: _normalize(value, key)};
  }

  if (value is List) {
    if (key == 'array') {
      return [for (final each in value) _encode(_number(each))];
    }

    return [for (final each in value) _normalize(each)];
  }

  if (key == 'size') {
    return (value! as num).toDouble();
  }

  return value;
}

void main() {
  final root = Directory.current.uri.resolve('../../');
  final files =
      (jsonDecode(File.fromUri(root.resolve('fixtures/values/obj_loader.json')).readAsStringSync())
              as Map<String, Object?>)['files']!
          as Map<String, Object?>;

  tearDown(() => setConsoleFunction(null));

  for (final MapEntry(key: file, value: expected) in files.entries) {
    group(file, () {
      final reference = expected! as Map<String, Object?>;
      final warnings = <String>[];
      setConsoleFunction((type, message, params) {
        if (type == 'warn') {
          warnings.add([message.replaceFirst(_prefix, ''), ...params].join(' '));
        }
      });
      final result = OBJLoader().parse(File.fromUri(root.resolve('fixtures/obj/$file')).readAsStringSync());
      setConsoleFunction(null);

      test('the group and its material libraries', () {
        expect(result.type, reference['type']);
        expect(result.materialLibraries, reference['materialLibraries']);
      });

      test('the children', () {
        final children = reference['children']! as List<Object?>;
        final actual = describe(result);
        expect(actual, hasLength(children.length));

        for (final (k, child) in children.indexed) {
          final want = _normalize(child)! as Map<String, Object?>;

          // E-OBJLOADER: the reference sets flatShading on line and points materials too.
          if (want['type'] != 'Mesh') {
            for (final m in want['materials']! as List<Object?>) {
              (m! as Map<String, Object?>)['flatShading'] = null;
            }
          }

          expect(actual[k], want, reason: '${want['name']} (child $k)');
        }
      });

      test('the warnings', () {
        expect(warnings, [
          for (final w in reference['warnings']! as List<Object?>) (w! as String).replaceFirst(_prefix, ''),
        ]);
      });
    });
  }
}
