## 0.1.0

- The first stable version: the toolchain of 0.1.0-dev.2, unchanged, on `ent_shaders` 0.1.0. Within 0.1 its API only
  grows; a change that breaks it comes with 0.2.0.

## 0.1.0-dev.2

- Internal: conditional expressions test one condition each; behaviour unchanged.

## 0.1.0-dev.1

- First release: the shader toolchain on `impellerc` that `ent_flutter` and `ent_opengl` compile their shaders with,
  formerly `ent_shaders`' build hook. A renderer compiles only for the platforms it supports and the registry's
  `renderers` map gives it.
