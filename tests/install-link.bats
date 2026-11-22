#!/usr/bin/env bats
setup() {
  # A real path from the caller's shell must never reach a fixture (KI-01).
  unset CODE_ROOT CODEX_SKILLS_DIR CLAUDE_CONFIG_DIR
  T="$(mktemp -d)"
  SCRIPT="$BATS_TEST_DIRNAME/../install-link.sh"
  mkdir "$T/source" "$T/link"
  echo original > "$T/link/keep"
}
teardown() { rm -rf "$T"; }
@test "missing source leaves the existing setup directory enabled" {
  run bash "$SCRIPT" "$T/missing" "$T/link"
  [ "$status" -eq 1 ]
  [[ "$output" == *"SOURCE"* ]] || false
  [ -f "$T/link/keep" ]
  [ ! -e "$T/link.local.bak" ]
}
@test "link failure restores the original setup directory" {
  mkdir "$T/bin"
  printf '#!/bin/sh\nexit 1\n' > "$T/bin/ln"
  chmod +x "$T/bin/ln"
  PATH="$T/bin:$PATH" run bash "$SCRIPT" "$T/source" "$T/link"
  [ "$status" -eq 1 ]
  [[ "$output" == *"LINK FAILED"* ]] || false
  [ -f "$T/link/keep" ]
}
@test "successful link keeps original backup and resolves to physical source" {
  run bash "$SCRIPT" "$T/source" "$T/link"
  [ "$status" -eq 0 ]
  [ -L "$T/link" ]
  [ -f "$T/link.local.bak/keep" ]
  [ "$(cd "$T/link" && pwd -P)" = "$(cd "$T/source" && pwd -P)" ]
}
@test "rerunning a correct link succeeds and retains the original backup" {
  bash "$SCRIPT" "$T/source" "$T/link"
  run bash "$SCRIPT" "$T/source" "$T/link"
  [ "$status" -eq 0 ]
  [ -f "$T/link.local.bak/keep" ]
}

@test "QC T2-1: moved sources repoint repeatedly without consuming the directory backup" {
  bash "$SCRIPT" "$T/source" "$T/link"
  mkdir "$T/second" "$T/third"
  for source in second third; do
    run bash "$SCRIPT" "$T/$source" "$T/link"
    [ "$status" -eq 0 ]
    [ "$(readlink "$T/link")" = "$(cd "$T/$source" && pwd -P)" ]
    [ "$(cat "$T/link.local.bak/keep")" = original ]
  done
}

@test "QC T2-1: candidate link failure never moves the destination" {
  mkdir "$T/bin"
  printf '#!/bin/sh\nexit 1\n' > "$T/bin/ln"
  printf '#!/bin/sh\necho moved >> "%s"\nexec /bin/mv "$@"\n' "$T/moves" > "$T/bin/mv"
  chmod +x "$T/bin/ln" "$T/bin/mv"
  PATH="$T/bin:$PATH" run bash "$SCRIPT" "$T/source" "$T/link"
  [ "$status" -eq 1 ]
  [ -f "$T/link/keep" ]
  [ ! -e "$T/moves" ]
}

@test "the caller's CODE_ROOT, CODEX_SKILLS_DIR and CLAUDE_CONFIG_DIR never reach a test" {
  # Fails if setup keeps a real path from the shell running the suite. The variables are
  # seeded here, then setup runs again, so the test does not rely on a clean caller.
  run bash -c '
    export CODE_ROOT=/nonexistent/code CODEX_SKILLS_DIR=/nonexistent/codex CLAUDE_CONFIG_DIR=/nonexistent/claude
    load() { :; }
    source "$1"
    setup >/dev/null 2>&1 || exit 3
    left="${CODE_ROOT:-}${CODEX_SKILLS_DIR:-}${CLAUDE_CONFIG_DIR:-}"
    teardown >/dev/null 2>&1 || true
    [ -z "$left" ]' _ "$BATS_TEST_FILENAME"
  [ "$status" -eq 0 ]
}
