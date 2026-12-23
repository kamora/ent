# landing

The website of Ent Engine, built with [Jaspr](https://jaspr.site) into static pages any static host can serve. Its own
pages are in `content/` (the front page); the guides are the repository's `docs/`, read as they are, so the site and
the repository never say different things. The art in `web/` links to `media/`.

```sh
dart pub get
dart run jaspr_cli:jaspr build --port 8077   # writes build/jaspr/
```

Two things the build needs on this machine:

- `which dart` must be the Dart inside the Flutter SDK (Jaspr refuses Homebrew's `dart` link): put
  `$(dirname $(readlink -f $(which flutter)))/cache/dart-sdk/bin` first on `PATH`.
- `--port` names a free port for the server that renders the pages; the default, 8080, may be taken.

Code blocks are highlighted in Dart only, the one grammar the highlighter has; the others show as plain code
(`lib/code.dart`).
