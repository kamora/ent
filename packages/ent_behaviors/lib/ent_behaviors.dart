/// Behaviors for Ent Engine: what the objects of a level do. An object names its behaviors, with their settings, in
/// its custom data under [behaviorsKey], as Ent Lab sets them; a game's [Behaviors] registry turns each name into a
/// [Behavior] of its [BehaviorType], and starts it on the game's [Game], which runs it with the game's time.
///
/// [Behaviors.standard] knows the standard types: spin, bob, mover, spawn and clip. A game adds its own with
/// [Behaviors.add]. Each type declares its [BehaviorSetting]s, so an editor can show and set them.
library;

import 'dart:math' as math;

import 'package:ent/ent.dart';

part 'src/setting.dart';
part 'src/behavior.dart';
part 'src/behaviors.dart';
part 'src/standard.dart';
