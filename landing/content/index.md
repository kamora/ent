---
title: Ent Engine
description: A 3D game engine for Dart, drawn on the GPU by Flutter.
---

# Ent Engine

A 3D game engine for Dart, drawn on the GPU by Flutter. Build scenes in Dart and show them in your Flutter app: the
engine is pure Dart (scenes, materials, lights, animation, model loading, a game layer, voxels), with two renderers,
one on Flutter GPU and one on OpenGL ES, and an audio backend.

![Ent Engine's mascot, an old tree spirit](/concept.jpg)

[Start with the quickstart](/quickstart): a new app that draws a lit, turning cube, in five steps.

## Platforms

| Platform | `ent_flutter` (Flutter GPU) | `ent_opengl` (OpenGL ES) |
| --- | --- | --- |
| macOS | Yes, on Metal | Yes, ANGLE on Metal |
| iOS | Yes, on Metal | No |
| Android | Only where Impeller runs on Vulkan | Yes, the system's OpenGL ES |
| Windows, Linux, web | No | No |

## Packages

Every package is on [pub.dev](https://pub.dev/packages/ent_flutter), version 0.1.0, with its API reference there.

| Package | What it is |
| --- | --- |
| [`ent`](https://pub.dev/packages/ent) | The engine in pure Dart: scenes, loaders, controls, post-processing and a game layer. |
| [`ent_flutter`](https://pub.dev/packages/ent_flutter) | The Flutter GPU renderer. Exports all of `ent` and `EntView`. |
| [`ent_opengl`](https://pub.dev/packages/ent_opengl) | The OpenGL ES renderer, on ANGLE on macOS. Exports all of `ent` and `EntView`. |
| [`ent_audio`](https://pub.dev/packages/ent_audio) | Plays `ent`'s sounds, positional with HRTF, on miniaudio. |
| [`ent_renderer`](https://pub.dev/packages/ent_renderer) | The renderer core both renderers share. |
| [`ent_shaders`](https://pub.dev/packages/ent_shaders) | The shaders every renderer shares. |
| [`ent_impeller`](https://pub.dev/packages/ent_impeller) | The toolchain that compiles them when the app is built. |
