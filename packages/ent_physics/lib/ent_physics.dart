/// Physics for Ent Engine: [SphereBody]s against static [MeshCollider]s and [BoxCollider]s in a [PhysicsWorld],
/// stepped at a fixed rate with PhysX's contact rules, as Unity's physics plays.
///
/// Materials combine their bounce and friction as Unity's PhysicMaterials do, a contact bounces only above the
/// world's bounce threshold, contacts start a contact offset before touching, sinking in is corrected on position only,
/// friction spins a body as well as slowing it, and triangles are one-sided. Bodies do not collide with each other.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ent/ent.dart';

part 'src/material.dart';
part 'src/collider.dart';
part 'src/body.dart';
part 'src/world.dart';
