#!/bin/bash
# Tags the current commit with the newest version in CHANGELOG.md, unless that tag exists, and
# creates the version's release page.
set -euo pipefail

version="$(sed -nE 's/^## \[([0-9]+\.[0-9]+\.[0-9]+)\].*/\1/p' CHANGELOG.md | head -n 1)"
[ -n "$version" ] || { echo "no released version in CHANGELOG.md"; exit 0; }
tag="v$version"

# Assigned first, so a remote that cannot be read stops the script instead of looking untagged.
existing="$(git ls-remote origin "refs/tags/$tag")"
if [ -n "$existing" ]; then
  echo "$tag is already published"
else
  git tag "$tag"
  git push origin "refs/tags/$tag"
fi

bash "$(dirname -- "${BASH_SOURCE[0]}")/release-page.sh" "$version"
