#!/bin/bash
# Tags the current commit with the newest version in CHANGELOG.md, unless that tag exists.
set -euo pipefail

version="$(sed -nE 's/^## \[([0-9]+\.[0-9]+\.[0-9]+)\].*/\1/p' CHANGELOG.md | head -n 1)"
[ -n "$version" ] || { echo "no released version in CHANGELOG.md"; exit 0; }
tag="v$version"

# Assigned first, so a remote that cannot be read stops the script instead of looking untagged.
existing="$(git ls-remote origin "refs/tags/$tag")"
[ -z "$existing" ] || { echo "$tag is already published"; exit 0; }

git tag "$tag"
git push origin "refs/tags/$tag"
