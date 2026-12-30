## 0.1.0

- The first stable version: the API of 0.1.0-dev.1, unchanged, on `ent` 0.2.0. Within 0.1 its API only grows; a
  change that breaks it comes with 0.2.0.

## 0.1.0-dev.1

- The first version, on `ent` 0.1.0: `SphereBody`s against static `MeshCollider`s (from triangles or from any
  `Mesh` through its world matrix) and `BoxCollider`s in a `PhysicsWorld`, with triggers, contact and trigger events,
  Unity-style `freezePosition` and `freezeRotation`, and `attach` to step at a fixed rate in a `Game`.
- PhysX's contact rules, as Unity plays them: `PhysicsMaterial`s combine by the stricter of their modes, contacts
  bounce only above the bounce threshold and are not pushed out when they do, sinking in is corrected on position
  only, friction acts at the contact point and turns the body, and triangles are one-sided.
- Bodies do not collide with each other yet; there are no dynamic boxes and no joints.
