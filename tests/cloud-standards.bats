#!/usr/bin/env bats
#
# The setup snippet claude-setup step 4b prints for a cloud environment. It is extracted from
# SKILL.md and run against a local bare repository standing in for GitHub, with the network
# protocols off and HOME and TMPDIR in a temp folder. Each test names what turns it red.

setup() {
  unset CODE_ROOT CODEX_SKILLS_DIR CLAUDE_CONFIG_DIR
  export TEST_TMP="$(mktemp -d)"
  export HOME="$TEST_TMP/home" TMPDIR="$TEST_TMP/tmp"
  mkdir -p "$HOME" "$TMPDIR"
  local here; here="$(cd "$(dirname "$BATS_TEST_FILENAME")" && pwd)"
  SKILL="$(dirname "$here")/claude-setup/SKILL.md"
  SNIPPET="$TEST_TMP/snippet.sh"
  awk '/^# fence: cloud-standards$/ {on=1; next} on && /^```/ {exit} on' "$SKILL" > "$SNIPPET"
  [ -s "$SNIPPET" ] || { echo "no cloud-standards fence in SKILL.md"; return 1; }
  # A stand-in for the public repository, reached only through the rewrite below.
  SRC="$TEST_TMP/src"
  mkdir -p "$SRC/standards"
  printf 'core rules\n' > "$SRC/standards/core.md"
  printf 'claude rules\n' > "$SRC/standards/claude.md"
  git -C "$SRC" init -q && git -C "$SRC" add . \
    && git -C "$SRC" -c user.name=t -c user.email=t@example.invalid commit -qm init
  git clone -q --bare "$SRC" "$TEST_TMP/remote.git"
  export GIT_CONFIG_GLOBAL="$TEST_TMP/gitconfig" GIT_CONFIG_NOSYSTEM=1 GIT_ALLOW_PROTOCOL=file
  # macOS mktemp ignores TMPDIR without a template; this one honours it and logs each folder,
  # so a test can see whether the clone was cleaned up.
  mkdir -p "$TEST_TMP/bin"
  printf '#!/bin/sh\nd="$(/usr/bin/mktemp -d "$TMPDIR/tmp.XXXXXX")" && echo "$d" >> "$TEST_TMP/made" && echo "$d"\n' > "$TEST_TMP/bin/mktemp"
  chmod +x "$TEST_TMP/bin/mktemp"
  export PATH="$TEST_TMP/bin:$PATH"
  git config --file "$GIT_CONFIG_GLOBAL" url."$TEST_TMP/remote.git".insteadOf \
    https://github.com/rahulragunathan/dev-setup
}

teardown() { [ -n "${TEST_TMP:-}" ] && rm -rf "$TEST_TMP"; }

# republish: commit the source's current state and replace the bare repository with it.
republish() {
  git -C "$SRC" add -A && git -C "$SRC" -c user.name=t -c user.email=t@example.invalid commit -qm change
  rm -rf "$TEST_TMP/remote.git" && git clone -q --bare "$SRC" "$TEST_TMP/remote.git"
}

@test "installs the standards whole, marked with the commit, and leaves nothing else" {
  # Fails if the file differs from the two standards under a commit line, or the clone or
  # anything else persists outside ~/.claude.
  run bash "$SNIPPET"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  sha="$(git -C "$SRC" rev-parse --short HEAD)"
  printf '<!-- dev-setup %s -->\ncore rules\nclaude rules\n' "$sha" > "$TEST_TMP/expected"
  cmp "$TEST_TMP/expected" "$HOME/.claude/CLAUDE.md"
  [ -s "$TEST_TMP/made" ] || false
  [ -z "$(ls -A "$TMPDIR")" ] || false
  [ "$(ls -A "$HOME")" = .claude ] || false
  [ "$(ls -A "$HOME/.claude")" = CLAUDE.md ] || false
}

@test "a failed clone exits non-zero and leaves CLAUDE.md alone" {
  # Fails if an unreachable repository still writes, or truncates, the instructions file.
  mkdir -p "$HOME/.claude"; printf 'old\n' > "$HOME/.claude/CLAUDE.md"
  rm -rf "$TEST_TMP/remote.git"
  run bash "$SNIPPET"
  [ "$status" -ne 0 ] || false
  [ "$(cat "$HOME/.claude/CLAUDE.md")" = old ] || false
  [ -s "$TEST_TMP/made" ] || false
  [ -z "$(ls -A "$TMPDIR")" ] || false
}

@test "a missing standards file exits non-zero and leaves CLAUDE.md alone" {
  # Fails if a renamed standards file yields a partial instructions file.
  mkdir -p "$HOME/.claude"; printf 'old\n' > "$HOME/.claude/CLAUDE.md"
  git -C "$SRC" rm -q standards/claude.md && republish
  run bash "$SNIPPET"
  [ "$status" -ne 0 ] || false
  [ "$(cat "$HOME/.claude/CLAUDE.md")" = old ] || false
}

@test "a standards file that is a symlink is refused" {
  # Fails if a link in the repository can pull another file's contents into the instructions.
  mkdir -p "$HOME/.claude"; printf 'old\n' > "$HOME/.claude/CLAUDE.md"
  rm "$SRC/standards/core.md" && ln -s /etc/hosts "$SRC/standards/core.md" && republish
  run bash "$SNIPPET"
  [ "$status" -ne 0 ] || false
  [[ "$output" == *"not a file: standards/core.md"* ]] || false
  [ "$(cat "$HOME/.claude/CLAUDE.md")" = old ] || false
}

@test "appended to an existing setup script, it keeps that script's EXIT trap" {
  # Fails if the snippet replaces the surrounding script's cleanup handler.
  { echo "trap 'echo OUTER-CLEANUP' EXIT"; cat "$SNIPPET"; echo 'echo after'; } > "$TEST_TMP/outer.sh"
  run bash "$TEST_TMP/outer.sh"
  [ "$status" -eq 0 ] || false
  [[ "$output" == *"after"* && "$output" == *"OUTER-CLEANUP"* ]] || false
}
