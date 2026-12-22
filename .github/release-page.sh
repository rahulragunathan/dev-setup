#!/bin/bash
# Creates the release page for one tagged version from its CHANGELOG.md section, unless it exists.
#   GITHUB_REPOSITORY=owner/repo bash release-page.sh <version>
set -euo pipefail

version="${1:?usage: release-page.sh <version>}"
tag="v$version"
if gh release view "$tag" --repo "$GITHUB_REPOSITORY" >/dev/null 2>&1; then
  echo "$tag already has a release page"
  exit 0
fi

page="$(python3 -I "$(dirname -- "${BASH_SOURCE[0]}")/release_notes.py" "$version" "$GITHUB_REPOSITORY")"
# --verify-tag, because gh would otherwise create a missing tag on the default branch.
tail -n +3 <<< "$page" |
  gh release create "$tag" --repo "$GITHUB_REPOSITORY" --verify-tag --title "$(head -n 1 <<< "$page")" --notes-file -
