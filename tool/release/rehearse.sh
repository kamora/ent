#!/bin/sh
# Rehearses a release on a local pub repository (tool/release/README.md): publishes the packages to it from the
# committed tree, compares each archive with the commit, then builds fresh apps that depend on them by version and
# runs their tests on macOS and builds them for iOS and Android.
# Usage: tool/release/rehearse.sh [work directory]   (default: a new directory under $TMPDIR)
# The packages are published in order: ent, ent_shaders, ent_impeller, ent_renderer, ent_flutter, ent_opengl, ent_audio,
# ent_physics, ent_particles, ent_behaviors.
set -u

repo=$(cd "$(dirname "$0")/../.." && pwd)
kit=$repo/tool/release
work=${1:-$(mktemp -d "${TMPDIR:-/tmp}/ent-rehearsal.XXXXXX")}
port=8099
report=$work/report.txt
packages="ent ent_shaders ent_impeller ent_renderer ent_flutter ent_opengl ent_audio ent_physics ent_particles ent_behaviors"

mkdir -p "$work/store" "$work/home" "$work/pubcache" "$work/pubcache_apps" "$work/logs"
: > "$report"
echo "work directory: $work"

if [ -n "$(git -C "$repo" status --porcelain --untracked-files=no -- packages)" ]; then
	echo "packages/ has uncommitted changes: commit them first, so the archives can match the commit." >&2
	exit 1
fi

# Records one step's result: its name, exit code and the last line of its log that says how it went.
step() {
	name=$1
	shift
	"$@" > "$work/logs/$name.log" 2>&1
	code=$?
	echo "$name: exit $code | $(grep -E 'All tests passed|Some tests failed|Built |Message from server|rror' "$work/logs/$name.log" | tail -1 | cut -c1-160)" | tee -a "$report"
}

# The server, with its own HOME and pub caches so the real pub credentials and cache are never touched.
(cd "$kit/server" && dart pub get > "$work/logs/server-get.log" 2>&1)
(cd "$kit/server" && exec dart run bin/server.dart "$work/store" $port > "$work/logs/server.log" 2>&1) &
server=$!
trap 'kill $server 2>/dev/null' EXIT

for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
	grep -q serving "$work/logs/server.log" 2>/dev/null && break
	sleep 1
done

home=$HOME
cache=${PUB_CACHE-}
hosted=${PUB_HOSTED_URL-}
export HOME=$work/home PUB_HOSTED_URL=http://localhost:$port PUB_CACHE=$work/pubcache
echo local | dart pub token add "$PUB_HOSTED_URL" > /dev/null 2>&1

for p in $packages; do
	step "publish-$p" sh -c "cd '$repo/packages/$p' && dart pub publish --force"

	# Publishing resolves the package against the local repository; its committed lockfile stays as it was.
	git -C "$repo" checkout -- "packages/$p/pubspec.lock" 2>/dev/null
done

# Publishing also left each package's .dart_tool pointing into this rehearsal's pub cache, which is gone once the work
# directory is: resolves each package again from its restored lockfile, with the real HOME, pub cache and pub server.
restore() (
	cd "$repo/packages/$1" || exit 1
	export HOME="$home"
	unset PUB_CACHE PUB_HOSTED_URL
	if [ -n "$cache" ]; then
		export PUB_CACHE="$cache"
	fi

	if [ -n "$hosted" ]; then
		export PUB_HOSTED_URL="$hosted"
	fi

	flutter pub get
)

for p in $packages; do
	step "restore-$p" restore "$p"
done

# Each archive against the commit, file for file; pub leaves out pubspec.lock and .gitignore files.
commit=$(git -C "$repo" rev-parse --short HEAD)

for archive in "$work"/store/*.tar.gz; do
	name=$(basename "$archive" .tar.gz)
	p=${name%-[0-9]*}
	x=$work/compare/$name
	mkdir -p "$x/a" "$x/g"
	tar -xzf "$archive" -C "$x/a"
	git -C "$repo" archive "$commit" "packages/$p" | tar -x -C "$x/g"
	(cd "$x/a" && find . -type f | sort > ../a.txt)
	(cd "$x/g/packages/$p" && find . -type f | sort > "$x/g.txt")
	differing=0

	while read -r f; do
		cmp -s "$x/a/$f" "$x/g/packages/$p/$f" || differing=$((differing + 1))
	done < "$x/a.txt"

	echo "archive $name vs $commit: $(wc -l < "$x/a.txt" | tr -d ' ') files, not in the commit: $(comm -23 "$x/a.txt" "$x/g.txt" | wc -l | tr -d ' '), differing: $differing, left out: $(comm -13 "$x/a.txt" "$x/g.txt" | tr '\n' ' ')" | tee -a "$report"
done

# Fresh apps: flutter's templates, then the kit's pubspec, shader registry and tests. They build with the real HOME
# (Gradle, Xcode), resolving our packages from the local repository into a pub cache of their own.
export HOME=$home PUB_CACHE=$work/pubcache_apps

for a in gpu gl audio; do
	case $a in
		gpu) platforms=macos,ios ;;
		gl) platforms=macos,android ;;
		audio) platforms=macos,ios,android ;;
	esac

	app=$work/${a}app
	flutter create --platforms=$platforms --project-name ${a}app "$app" > "$work/logs/create-$a.log" 2>&1
	rm -rf "$app/test" "$app/analysis_options.yaml"
	cp -R "$kit/apps/$a/." "$app/"
	printf "import 'package:flutter/widgets.dart';\n\nvoid main() => runApp(const SizedBox());\n" > "$app/lib/main.dart"
done

# Flutter GPU is off unless the app turns it on.
for plist in "$work/gpuapp/macos/Runner/Info.plist" "$work/gpuapp/ios/Runner/Info.plist"; do
	perl -0pi -e 's|<dict>\n|<dict>\n\t<key>FLTEnableFlutterGPU</key>\n\t<true/>\n|' "$plist"
done

for a in gpu gl audio; do
	cd "$work/${a}app" || exit 1
	step "$a-get" flutter pub get
	echo "$a resolves: $(grep -o 'ent[a-z_]*-[0-9][^"/]*' .dart_tool/package_config.json | sort -u | tr '\n' ' ')" | tee -a "$report"
	step "$a-analyze" dart analyze

	# A test run looks for the shader bundle before the build hook makes it, so a build comes first.
	step "$a-build-macos" flutter build macos --debug

	for t in integration_test/*_test.dart; do
		step "$a-$(basename "$t" .dart)-macos" flutter test "$t" -d macos
	done
done

cd "$work/gpuapp" && step gpu-build-ios flutter build ios --no-codesign
cd "$work/audioapp" && step audio-build-ios flutter build ios --no-codesign
cd "$work/glapp" && step gl-build-apk flutter build apk --debug
cd "$work/audioapp" && step audio-build-apk flutter build apk --debug

echo "report: $report"
