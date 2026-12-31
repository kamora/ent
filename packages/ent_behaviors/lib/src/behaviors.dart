part of '../ent_behaviors.dart';

/// The custom data key under which an object lists its behaviors: a list of entries, each a map with the `type` of a
/// [BehaviorType] and its settings.
const behaviorsKey = 'behaviors';

/// A game's registry of [BehaviorType]s by name, which makes and starts the behaviors of a level.
class Behaviors {
  /// A registry of [types].
  Behaviors([Iterable<BehaviorType> types = const []]) {
    types.forEach(add);
  }

  /// A registry of the standard types: [spinBehavior], [bobBehavior], [moverBehavior], [spawnBehavior] and
  /// [clipBehavior].
  factory Behaviors.standard() => Behaviors(standardBehaviors);

  final Map<String, BehaviorType> _types = {};

  /// The types it knows, in the order they were added.
  Iterable<BehaviorType> get types => _types.values;

  /// The type named [name], if it knows one.
  BehaviorType? operator [](String name) => _types[name];

  /// Adds [type], in place of a type of the same name.
  void add(BehaviorType type) => _types[type.name] = type;

  /// Makes the behaviors every object under [root], [root] included, lists in its custom data, and starts them in
  /// [game] with [camera]. An entry whose type it does not know, or that is not a map with a `type`, is left out and
  /// named in [unknown], as `type on object`, so the game can say so rather than skip it in silence.
  List<Behavior> start(Object3D root, Game game, Camera camera, {List<String>? unknown}) {
    final made = <Behavior>[];
    root.traverse((object) {
      final list = object.userData[behaviorsKey];

      if (list is! List) {
        return;
      }

      for (final entry in list) {
        if (entry is! Map<String, Object?>) {
          unknown?.add('$entry on ${object.name}');
          continue;
        }

        final type = _types[entry['type']];

        if (type == null) {
          unknown?.add('${entry['type']} on ${object.name}');
          continue;
        }

        made.add(type.make(object, entry));
      }
    });

    for (final behavior in made) {
      behavior.start(game, camera);
    }

    return made;
  }
}
