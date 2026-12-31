part of '../ent_behaviors.dart';

/// What kind of value a [BehaviorSetting] holds, so an editor knows which field to show.
enum BehaviorSettingKind {
  /// A number.
  number,

  /// One of the axes, `x`, `y` or `z`.
  axis,

  /// Three numbers, as a list.
  vector,

  /// The name of one of the object's animation clips.
  clip,
}

/// A setting of a [BehaviorType]: the [key] it is stored under in the behavior's entry, its [label], its [kind], and
/// the [value] it has when the level gives none.
class BehaviorSetting {
  const BehaviorSetting(this.key, this.label, this.kind, this.value);

  final String key;
  final String label;
  final BehaviorSettingKind kind;

  /// The value when the level gives none: a number, an axis name, a list of three numbers, or a clip's name, where an
  /// empty name means the object's first clip.
  final Object value;
}
