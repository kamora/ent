#!/bin/sh
# Checks a published version against the commit it was published from: waits until pub.dev lists it (up to 15
# minutes), downloads its archive and compares it file by file with the package's files at that commit.
# Usage: tool/release/verify.sh <package> <version> <commit>
set -u

p=$1
v=$2
commit=$3
repo=$(cd "$(dirname "$0")/../.." && pwd)
x=$(mktemp -d "${TMPDIR:-/tmp}/ent-verify.XXXXXX")
api=https://pub.dev/api/packages/$p
i=0

until curl -sf -H 'accept: application/vnd.pub.v2+json' "$api" | grep -q "\"version\":\"$v\""; do
	i=$((i + 1))

	if [ $i -gt 90 ]; then
		echo "$p $v: not listed after 15 minutes"
		exit 1
	fi

	sleep 10
done

url=$(curl -sf -H 'accept: application/vnd.pub.v2+json' "$api" | python3 -c "import json, sys; print([x['archive_url'] for x in json.load(sys.stdin)['versions'] if x['version'] == '$v'][0])")
mkdir -p "$x/a" "$x/g"

if ! curl -sfL "$url" | tar -xz -C "$x/a"; then
	echo "$p $v: download failed"
	exit 1
fi

git -C "$repo" archive "$commit" "packages/$p" | tar -x -C "$x/g"
(cd "$x/a" && find . -type f | sort > ../a.txt)
(cd "$x/g/packages/$p" && find . -type f | sort > "$x/g.txt")
differing=0

while read -r f; do
	if ! cmp -s "$x/a/$f" "$x/g/packages/$p/$f"; then
		differing=$((differing + 1))
		echo "  differs: $f"
	fi
done < "$x/a.txt"

echo "$p $v: listed; $(wc -l < "$x/a.txt" | tr -d ' ') files, not in $commit: $(comm -23 "$x/a.txt" "$x/g.txt" | wc -l | tr -d ' '), differing: $differing, left out: $(comm -13 "$x/a.txt" "$x/g.txt" | tr '\n' ' ')"
rm -rf "$x"
[ $differing -eq 0 ]
