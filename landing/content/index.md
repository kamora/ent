---
title: Ent Engine
description: Build 3D scenes and games in Dart, inside your Flutter app. Open source, MIT licensed, for macOS, iOS and Android.
---

# Your world. Built in Dart.

Ent is a 3D engine for Dart and Flutter. Build scenes, bring characters to life and put Flutter's interface around
them, all in the same app, in the same language.

[Build your first scene](/quickstart) · [Explore the source](https://github.com/kamora/ent)

![Ent Engine's official mascot, an old tree spirit, smoking](/concept.jpg)

## From a turning cube to a living world

Start small, then give your scene somewhere to go.

- **Scenes with depth.** Cameras, geometry, lights and shadows, with physically based materials and environment maps.
- **Models in motion.** Load glTF and GLB assets, animate skeletons and blend morph targets.
- **A finishing touch.** Add bloom, anti-aliasing and other post-processing effects.
- **Interaction built in.** Pick objects, handle pointer input and explore with orbit controls.
- **Flutter around it.** Place your scene in an `EntView` widget and build the surrounding interface with Flutter.
- **Sound in space.** Add audio through `ent_audio`, including positional sound with HRTF.

The engine's scene code is pure Dart. Choose the renderer for your target platform without rewriting your world.

[Read the usage guide](/usage)

## See it in motion

The examples are working apps, with source you can inspect and run.

### A small beginning

![The quickstart's cube, lit and turning](/clips/cube.gif)

A lit, turning cube. The quickstart takes you from a new Flutter app to your first rendered scene on macOS in five
steps.

[Follow the quickstart](/quickstart) · [Cube source](https://github.com/kamora/ent/blob/master/examples/worm/lib/getting_started.dart)

### A little character

![The worm example: a skinned glTF worm wiggling, its shadow on the ground](/clips/worm.gif)

A skinned glTF worm moving under a shadow-casting light: model loading, skeletal animation and shadows in one scene.

[Worm source](https://github.com/kamora/ent/tree/master/examples/worm)

### A world to disturb

![The voxels example: from the beach, rockets blast craters in the grass while the creatures run](/clips/voxels.gif)

A voxel landscape with a character, roaming creatures and blasts that reshape the terrain.

[Voxels source](https://github.com/kamora/ent/tree/master/examples/voxels)

These demos run as native apps, not in the browser.

## Choose your platform

Ent supports macOS, iOS and Android. Two renderers share the same scene API.

| Platform | Flutter GPU · `ent_flutter` | OpenGL ES · `ent_opengl` |
| --- | --- | --- |
| macOS | Metal | ANGLE on Metal |
| iOS | Metal | Not supported |
| Android | Requires Impeller on Vulkan | System OpenGL ES |

Flutter GPU is still a preview feature of Flutter, even though Ent 0.1.0 is a stable release. Check the renderer's
requirements and limitations before choosing your target devices.

Windows, Linux and web are not currently supported.

[Flutter GPU guide](/flutter-gpu) · [OpenGL ES guide](/opengl)

## Documentation for you and your AI assistant

Learn the engine from the [quickstart](/quickstart), then explore [scene controls and model loading](/usage),
[shader setup](/shader-variants) and [audio](/audio).

Ent also includes a read-only MCP server for AI-assisted development. It searches and retrieves the project's
documentation for a specified Ent version line, without receiving your application's source code.

The hosted endpoint is not available yet. Server source and run instructions are available in the repository.

[MCP server](https://github.com/kamora/ent/tree/master/mcp) · [API reference](https://pub.dev/packages/ent)

## Open source, with room to grow

Ent 0.1.0 is the first stable release. Within the 0.1 line, the API only grows; breaking changes come with 0.2.0.

Inspired by three.js, Ent makes its own design choices for Dart and games. It is not a compatibility port.

Ent is developed by **KAMORA Ltd.** and released under the **MIT licence**. Explore it, build with it, and help shape
what comes next.

[Get started](/quickstart) · [Roadmap](/implementation-roadmap) · [GitHub](https://github.com/kamora/ent) ·
[MIT licence](https://github.com/kamora/ent/blob/master/LICENSE)
