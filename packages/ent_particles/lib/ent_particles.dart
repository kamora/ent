/// Particle systems for Ent Engine, modelled on three.quarks and played as Unity's particle systems play.
///
/// A [ParticleSystem] emits particles from an [EmitterShape] over time and in [Burst]s, starts each with values drawn
/// from [ValueGenerator]s and [ColorGenerator]s, moves them by gravity and its [Behavior]s, and draws them through
/// an InstancedMesh as billboards or meshes. Its instance colors have four components, so each particle has its own
/// alpha. A [ParticleEffect] is a group of systems read from JSON, as converted from Unity's prefabs.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ent/ent.dart';

part 'src/values.dart';
part 'src/shapes.dart';
part 'src/particle.dart';
part 'src/behaviors.dart';
part 'src/system.dart';
part 'src/effect.dart';
