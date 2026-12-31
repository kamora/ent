## 0.1.0-dev.1

- The first version, on `ent` 0.2.1: a `Behaviors` registry of `BehaviorType`s that makes and starts the behaviors
  the objects of a level list in their custom data (`behaviorsKey`), on a `Game`, naming the types it does not know.
- Five standard types, each declaring its `BehaviorSetting`s for an editor: spin, bob, mover, spawn and clip. A
  mover with a time of 0 or less stands still.
