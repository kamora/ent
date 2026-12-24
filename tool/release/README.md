# Release kit

What a release of Ent's packages is checked with before and after it goes to pub.dev. Publishing cannot be undone, so
the packages are first published to a pub repository on this machine and used from there, exactly as pub.dev would
serve them.

## Rehearse

```sh
tool/release/rehearse.sh [work directory]
```

From the committed tree (it refuses uncommitted changes under `packages/`), the script:

1. starts `server/`, a local pub repository on port 8099 that stores uploads and forwards every other package to
   pub.dev, with its own `HOME` and pub cache, so the real pub credentials and cache are never touched;
2. publishes `ent`, `ent_shaders`, `ent_impeller`, `ent_renderer`, `ent_flutter`, `ent_opengl`, `ent_audio`,
   `ent_physics` and `ent_particles` to it,
   in that order, and restores each package's lockfile afterwards;
3. compares each archive with the commit, file for file (pub leaves out `pubspec.lock` and `.gitignore` files);
4. creates three fresh apps from Flutter's templates and `apps/`, which depend on our packages by version (`any`: the
   local repository holds only the new versions):
   - `gpu`: `ent_flutter` on macOS and iOS; a red cube, and a voxel world with a VOX model, drawn on Flutter GPU;
   - `gl`: `ent_opengl` on macOS and Android; the red cube drawn on OpenGL ES;
   - `audio`: `ent_audio` on macOS, iOS and Android; HRTF panning offline, and a silent sound played on the device;
5. builds each app for macOS and runs its tests there, then builds the iOS and Android apps.

The result of each step is in `report.txt` in the work directory, and each step's log in `logs/`. The voxel test saves
its frame as `voxels.png` in the app's temporary directory and prints the path: look at it.

## Publish

Publish in the same order, each package once pub.dev lists the one before. Right after a publish, pub's version listing
lags, so the next package can fail to resolve ("doesn't match any versions") although pub.dev's API lists it: publish
it with a fresh `PUB_CACHE` (the credentials do not live there) and retry after a minute.

Then check each published version and tag it on the commit it was published from:

```sh
tool/release/verify.sh ent 0.1.0-dev.7 3d0fbe8
git tag -a ent-v0.1.0-dev.7 3d0fbe8 -m "ent 0.1.0-dev.7"
git push origin ent-v0.1.0-dev.7
```

`verify.sh` waits until pub.dev lists the version, downloads its archive and compares it with the commit.
