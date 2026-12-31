part of '../ent_behaviors.dart';

/// A behavior of one [object], made from an entry of its custom data: [settings] is that entry, its `type` included.
///
/// [start] runs once, when [Behaviors.start] starts the level; a behavior that acts every frame schedules itself
/// there on the game, with [object] as the task's owner, so it stops when the object leaves the scene, stands still
/// while the game is paused and follows its time scale.
///
/// A behavior that moves, turns, scales or animates its object belongs outside a static branch ([Object3D.static]):
/// nothing there moves by itself, and a change there shows only after a [Object3D.refresh], which costs far more than
/// a draw.
abstract class Behavior {
  Behavior(this.object, this.settings);

  final Object3D object;
  final Map<String, Object?> settings;

  /// Starts the behavior in [game], whose [camera] shows the level.
  void start(Game game, Camera camera);

  /// The number setting [key], or [fallback] when the entry has none.
  double number(String key, double fallback) => switch (settings[key]) {
    final num value => value.toDouble(),
    _ => fallback,
  };

  /// The text setting [key], or [fallback] when the entry has none.
  String text(String key, String fallback) => switch (settings[key]) {
    final String value => value,
    _ => fallback,
  };

  /// The vector setting [key], a list of three numbers, or [fallback] when the entry has none.
  Vector3 vector(String key, Vector3 fallback) {
    final list = settings[key];

    if (list is! List) {
      return fallback.clone();
    }

    if (list.length != 3) {
      return fallback.clone();
    }

    return Vector3((list[0] as num).toDouble(), (list[1] as num).toDouble(), (list[2] as num).toDouble());
  }
}

/// Makes a [Behavior] of [object] from its entry, [settings].
typedef BehaviorMaker = Behavior Function(Object3D object, Map<String, Object?> settings);

/// A kind of behavior: the [name] entries give as their `type`, the [label] an editor shows, the [settings] it reads,
/// and how to [make] one.
class BehaviorType {
  const BehaviorType(this.name, this.label, this.make, {this.settings = const []});

  final String name;
  final String label;
  final BehaviorMaker make;
  final List<BehaviorSetting> settings;

  /// A new entry of this type, with every setting at its default.
  Map<String, Object?> entry() => {
    'type': name,
    for (final setting in settings) setting.key: setting.value is List ? List.of(setting.value as List) : setting.value,
  };
}
