#!/usr/bin/env bats
#
# .github/tag-release.sh, run in a clone of a local bare repository standing in for GitHub.
# Each test names what turns it red.

setup() {
  export TEST_TMP="$(mktemp -d)"
  export HOME="$TEST_TMP" GIT_CONFIG_GLOBAL="$TEST_TMP/gitconfig" GIT_CONFIG_NOSYSTEM=1
  git config --global user.name t
  git config --global user.email t@example.invalid
  local here; here="$(cd "$(dirname "$BATS_TEST_FILENAME")" && pwd)"
  SCRIPT="$(dirname "$here")/.github/tag-release.sh"
  REMOTE="$TEST_TMP/remote.git"
  git init -q --bare "$REMOTE"
  git init -q -b main "$TEST_TMP/work"
  cd "$TEST_TMP/work"
  git remote add origin "$REMOTE"
  release 1.2.0 1.1.0
  mkdir "$TEST_TMP/bin"
  printf '#!/bin/sh\n[ "$2" = view ] && exit 1\necho "$3" >> "$TEST_TMP/pages"\n' > "$TEST_TMP/bin/gh"
  chmod +x "$TEST_TMP/bin/gh"
  export PATH="$TEST_TMP/bin:$PATH" GITHUB_REPOSITORY=me/r
}

teardown() { cd /; [ -n "${TEST_TMP:-}" ] && rm -rf "$TEST_TMP"; }

# release: commit a CHANGELOG whose sections are the given versions, newest first.
release() {
  { printf '# Changelog\n\n## [Unreleased]\n'
    printf '\n## [%s] - 2026-01-01\n\n- A change.\n' "$@"; } > CHANGELOG.md
  git add CHANGELOG.md && git commit -qm "release $1"
}

tags() { git -C "$REMOTE" for-each-ref --format='%(refname:short) %(objectname)' refs/tags; }

@test "tags the newest released version at the current commit" {
  # Fails if it tags [Unreleased], an older version or another commit, or does not push.
  run bash "$SCRIPT"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(tags)" = "v1.2.0 $(git rev-parse HEAD)" ] || { tags; false; }
}

@test "leaves an existing tag where it is" {
  # Fails if a later CHANGELOG edit moves a published tag, or turns the workflow red.
  bash "$SCRIPT"; before="$(tags)"
  [ -n "$before" ] || false
  git commit -q --allow-empty -m "fix a typo"
  run bash "$SCRIPT"
  [ "$status" -eq 0 ] || false
  [ "$(tags)" = "$before" ] || false
}

@test "a changelog with no release is not tagged" {
  # Fails if a new repo gets a bare "v" tag, or its workflow goes red.
  printf '# Changelog\n\n## [Unreleased]\n' > CHANGELOG.md
  run bash "$SCRIPT"
  [ "$status" -eq 0 ] || false
  [ -z "$(tags)" ] || false
  [[ "$output" == *"no released version"* ]] || false
}

@test "a remote that cannot be read is a failure" {
  # Fails if an unreachable remote passes for a missing tag and the run still goes green.
  rm -rf "$REMOTE"
  run bash "$SCRIPT"
  [ "$status" -ne 0 ] || false
  [ -z "$(git tag)" ] || false
}

@test "a release gets its page, also when the tag was already there" {
  # Fails if tagging skips the page, or a tag pushed from a Mac leaves the release without one.
  bash "$SCRIPT"
  [ "$(cat "$TEST_TMP/pages")" = v1.2.0 ] || false
  bash "$SCRIPT"
  [ "$(grep -c v1.2.0 "$TEST_TMP/pages")" -eq 2 ] || { cat "$TEST_TMP/pages"; false; }
}
