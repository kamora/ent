## 0.1.1

- The instanced mesh vertex stage reads `instanceColor` as four components, alpha included, and `instanceUv`, each
  instance's uv offset and scale, which it applies to the uvs before the maps' transforms.

## 0.1.0

- The first stable version: the shaders and variant scheme of 0.1.0-dev.4, unchanged. Within 0.1 they only grow; a
  change that breaks them comes with 0.2.0.

## 0.1.0-dev.4

- `"quality": true` in a shader registry adds the `lambert` variant of each `physical` one (with the flags lambert
  has), which renderers draw standard and physical materials with below `Quality.high`. Any other value than `true`
  or `false` is a `FormatException`.

## 0.1.0-dev.3

- **Breaking for renderers:** the lit and shadow shaders read every shadow map from one shadow atlas, light texture 0,
  each light's map in its own region (LightInfo's `shadow_atlas`, the regions in `directional_shadow_size` and
  `spot_shadow_size`, and `point_shadow_origin`); light textures 1 to 5 hold the spot light maps, each named by
  `spot_cone.z`. A shadow read no longer chooses its sampler at run time, which made each of the physical program's 50
  reads a branch over six samplers. The new fixed shader `ShadowAtlasFragment` copies a map into its region. Needs a
  renderer that fills the atlas: `ent_renderer` 0.1.0-dev.7.

## 0.1.0-dev.2

- **Breaking:** the package holds only what every renderer shares: the GLSL, the list of fixed shaders and the variant
  scheme, in pure Dart. Its build hook and shader bundle are gone: each renderer package compiles the shaders with its
  own hook (through `ent_impeller`), and the app names its registry under the renderer, such as
  `hooks: user_defines: ent_flutter: shaders:`, instead of `ent_shaders:`. `strip` moved to `ent_impeller`.
- `readRenderers` reads the registry's `renderers` map, which says which renderer draws on which platform in an app
  that uses two.
- The output uniforms carry which way rows run (`rows`, `target_rows`), so a renderer can draw its targets bottom-up,
  as OpenGL ES does.

## 0.1.0-dev.1

- First release: the shaders of Ent Engine, moved out of `ent_flutter`, and the build hook that compiles them with
  the variants named in the app's `pubspec.yaml`.
