# ent_behaviors

Behaviors for [Ent Engine][ent]: what the objects of a level do. Each object names its behaviors, with their
settings, in its custom data, as Ent Lab, Ent's editor, sets them in its Object panel; a game's registry turns each
name into code and runs it on the game's `Game`. Pure Dart, on [`ent`][ent] alone.

- `Behaviors`: a registry of `BehaviorType`s by name. `Behaviors.standard()` knows the standard types; `add` puts
  in a game's own. `start(level, game, camera)` makes and starts every behavior the level lists, and names in
  `unknown` each entry whose type it does not know, so the game can say so rather than skip it in silence.
- `Behavior`: one object's behavior, made from its entry. `start` runs once; a behavior that acts every frame
  schedules itself on the game with its object as owner, so it stops when the object leaves the scene, stands still
  while the game is paused and follows its time scale.
- `BehaviorType`: a type's `name`, `label`, `settings` and maker. `BehaviorSetting`: a setting's key, label, kind
  (number, axis, vector or clip) and default, for an editor to show.

```dart
final game = Game(level);
final unknown = <String>[];
Behaviors.standard().start(level, game, camera, unknown: unknown);

for (final name in unknown) {
  print('no behavior "$name"');
}
```

## The standard behaviors

| Type | What it does | Settings (default) |
| --- | --- | --- |
| `spin` | turns steadily about an axis | `speed`, turns a second (0.25); `axis`, x, y or z (y) |
| `bob` | floats up and down | `height` (0.25); `speed`, times a second (0.5) |
| `mover` | travels by an offset and back, easing at both ends | `to`, three numbers (0, 1, 0); `time`, seconds one way (2) |
| `spawn` | the camera takes its place and turn in the world when the level starts | none |
| `clip` | plays one of the object's animation clips, over and over | `clip`, its name (the first) |

A behavior that moves, turns, scales or animates its object belongs outside a static branch (`Object3D.static`):
nothing there moves by itself, and a change there shows only after `refresh()`, which costs far more than a draw.
Spawn only reads its object's place, so it works in one.

## How a level lists them

Under the custom data key `behaviors`, a list of entries, each a map with the `type` and its settings:

```json
{
	"behaviors": [
		{"type": "spin", "speed": 1, "axis": "y"},
		{"type": "bob", "height": 0.2, "speed": 1}
	]
}
```

## A game's own behaviors

```dart
class Patrol extends Behavior {
  Patrol(super.object, super.settings);

  @override
  void start(Game game, Camera camera) {
    final speed = number('speed', 1);
    game.everyFrame((delta) => object.position.x += speed * delta, owner: object);
  }
}

final behaviors = Behaviors.standard()
  ..add(const BehaviorType('patrol', 'Patrol', Patrol.new, settings: [
    BehaviorSetting('speed', 'Speed', BehaviorSettingKind.number, 1.0),
  ]));
```

[ent]: https://pub.dev/packages/ent
