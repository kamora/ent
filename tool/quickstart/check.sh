#!/bin/sh
# Follows docs/quickstart.md in a new directory, with its own pub cache, so nothing comes from this repository: runs
# the page's commands and writes its files in order (the blocks marked `<!-- check: ... -->`), then runs the app on
# macOS in an integration test that saves its frame and fails unless the cube is drawn.
# Usage: tool/quickstart/check.sh [work directory]   (default: a new directory under $TMPDIR)
set -eu

repo=$(cd "$(dirname "$0")/../.." && pwd)
work=${1:-$(mktemp -d "${TMPDIR:-/tmp}/ent-quickstart.XXXXXX")}
mkdir -p "$work"
export PUB_CACHE="$work/pubcache"
echo "work directory: $work"

# Turns the page into a script: a `run` block is copied as it is, a `file` block becomes a heredoc that writes the
# file, an `append` block one that adds to it.
awk -v q="'" '
	/^<!-- check: / { action = $3; target = $4; next }
	/^```/ && action != "" && !open { open = 1; next }
	/^```/ && open {
		if (action != "run") {
			print "EOF_BLOCK"
		}
		open = 0
		action = ""
		next
	}
	open && action == "run" { print; next }
	open && body == 0 {
		print "cat " (action == "append" ? ">>" : ">") " " target " <<" q "EOF_BLOCK" q
		body = 1
	}
	open { print; next }
	{ body = 0 }
' "$repo/docs/quickstart.md" > "$work/steps.sh"

(cd "$work" && sh -eu steps.sh)

app="$work/hello_ent"
cd "$app"
flutter pub add 'dev:integration_test:{"sdk":"flutter"}' > /dev/null
mkdir -p integration_test
cp "$repo/tool/quickstart/app_test.dart" integration_test/
flutter analyze --fatal-infos
flutter build macos --debug > /dev/null
flutter test integration_test/app_test.dart -d macos
