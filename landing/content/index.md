---
title: Ent Engine
description: A free, open-source 3D game engine for Flutter, written in Dart. MIT licensed, for macOS, iOS and Android.
layout: home
---

<div class="hero">
<video autoplay muted loop playsinline poster="/clips/voxels-hero.jpg" aria-hidden="true"><source src="/clips/voxels-hero.mp4" type="video/mp4"></video>
<div class="wrap">
<h1>Your world. Built in Dart.</h1>
<p class="lede">Ent is a free, open-source 3D game engine for Flutter. Build the world, bring characters to life and put Flutter's interface around them, in one app and one language.</p>
<div class="actions">
<a class="button primary" href="/quickstart">Get started <span class="tag">0.1.0</span></a>
<a class="button" href="https://github.com/kamora/ent">View on GitHub</a>
</div>
<p class="meta">macOS, iOS and Android · <code>flutter pub add ent_flutter</code></p>
</div>
<span class="credit">The voxels example, running on Ent</span>
</div>

<section id="examples">
<div class="wrap">
<h2>Made with Ent</h2>
<p class="intro">The examples are working apps with their source in the repository. Every clip is recorded from the engine as it runs.</p>
<div class="showcase">
<a class="tile" href="https://github.com/kamora/ent/tree/master/examples/voxels">
<img src="/clips/voxels.gif" alt="From the beach, rockets blast craters in the grass while the creatures run">
<div class="caption"><h3>Voxels</h3><p>A landscape you can blast apart, with a character and creatures that flee.</p></div>
</a>
<div class="stack">
<a class="tile" href="https://github.com/kamora/ent/tree/master/examples/worm">
<img src="/clips/worm.gif" alt="A skinned glTF worm wiggling, its shadow on the ground">
<div class="caption"><h3>Worm</h3><p>A skinned glTF model with skeletal animation and shadows.</p></div>
</a>
<a class="tile" href="/quickstart">
<img src="/clips/cube.gif" alt="The quickstart's cube, lit and turning">
<div class="caption"><h3>First scene</h3><p>The quickstart's lit cube.</p></div>
</a>
</div>
</div>
</div>
</section>

<section>
<div class="wrap code">
<div>
<h2>A scene in one file</h2>
<p class="intro">A lit, turning cube is one Dart file in a new Flutter app.</p>
<ol class="steps">
<li><strong>Add the package</strong><span>One dependency for the engine, its renderer and its widgets.</span></li>
<li><strong>Build a scene</strong><span>Cameras, meshes, materials and lights, in plain Dart.</span></li>
<li><strong>Show it in Flutter</strong><span><code>EntView</code> is a widget like any other.</span></li>
</ol>
<a class="button" href="/quickstart">Read the quickstart</a>
</div>
<div>

```dart
final cube = Mesh(
  BoxGeometry(1, 1, 1),
  MeshStandardMaterial({'color': 0x44aa88, 'roughness': 0.4}),
);

final scene = Scene()
  ..add(cube)
  ..add(AmbientLight(0xffffff, 0.3))
  ..add(DirectionalLight(0xffffff, 2)..position.set(3, 5, 2));

runApp(
  EntView(
    renderer: renderer,
    scene: scene,
    camera: camera,
    // Turn the cube with the time since the view started.
    onFrame: (elapsed) =>
        cube.rotation.y = elapsed.inMicroseconds / 1e6,
  ),
);
```

</div>
</div>
</section>

<section>
<div class="wrap">
<h2>Everything a game needs to start</h2>
<p class="intro">The scene code is pure Dart. Pick a renderer per platform without rewriting your world.</p>
<div class="cells">
<div><h3>Scenes with depth</h3><p>Physically based materials, shadows, environment maps, bloom and anti-aliasing.</p></div>
<div><h3>Models in motion</h3><p>glTF and GLB, skeletal animation and morph targets.</p></div>
<div><h3>A game loop</h3><p>Pause, time scale, tweens and timers owned by the objects they move.</p></div>
<div><h3>Input</h3><p>Keyboard, pointer, joystick and touch buttons, mapped to named actions.</p></div>
<div><h3>Voxel worlds</h3><p>Chunked voxel terrain you can dig, blast and walk on, and <code>.vox</code> models.</p></div>
<div><h3>Sound in space</h3><p>Positional audio with HRTF through <code>ent_audio</code>.</p></div>
</div>
</div>
</section>

<section id="ai">
<div class="wrap pair">
<div class="card">
<h2>Runs where Flutter runs</h2>
<p>Two renderers share one scene API.</p>
<table>
<tr><th>Platform</th><th>Flutter GPU</th><th>OpenGL ES</th></tr>
<tr><td>macOS</td><td>Metal</td><td>ANGLE on Metal</td></tr>
<tr><td>iOS</td><td>Metal</td><td>Not supported</td></tr>
<tr><td>Android</td><td>Vulkan</td><td>OpenGL ES</td></tr>
</table>
<p class="note">Flutter GPU is still a preview feature of Flutter. Windows, Linux and web are not supported yet. See the <a href="/flutter-gpu">Flutter GPU</a> and <a href="/opengl">OpenGL ES</a> guides.</p>
</div>
<div class="card">
<h2>Docs your AI can read</h2>
<p>Ent's MCP server answers your assistant from the docs of the Ent version your app uses. It reads only the docs; your code never reaches it.</p>
<pre><code class="language-sh">claude mcp add --transport http ent \
  https://ent-engine.org/mcp \
  --header "Authorization: Bearer YOUR_KEY"</code></pre>
<div class="actions"><a class="button primary" href="/account">Get your free key</a></div>
<p class="note">Sign in with GitHub for your personal key. Works with any assistant that speaks MCP over HTTP.</p>
</div>
</div>
</section>

<section>
<div class="wrap open">
<div class="art"><img src="/concept.webp" alt="Ent Engine's mascot, an old tree spirit, smoking"></div>
<div>
<h2>Free and open source</h2>
<p>Ent is MIT licensed: use it, change it and ship it in your games. It is developed by KAMORA and inspired by three.js, with its own design for Dart and games.</p>
<p>Within 0.1 the API only grows; breaking changes come with 0.2.</p>
<div class="actions"><a class="button primary" href="https://github.com/kamora/ent">Star on GitHub</a><a class="button" href="/implementation-roadmap">See the roadmap</a></div>
</div>
</div>
</section>
