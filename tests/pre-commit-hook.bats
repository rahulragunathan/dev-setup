#!/usr/bin/env bats
#
# .githooks/pre-commit, the master copy of the hook private repos carry, run against a fake
# gitleaks. Each test names what turns it red.

setup() {
  export TEST_TMP="$(mktemp -d)"
  local here; here="$(cd "$(dirname "$BATS_TEST_FILENAME")" && pwd)"
  HOOK="$(dirname "$here")/.githooks/pre-commit"
}

teardown() { [ -n "${TEST_TMP:-}" ] && rm -rf "$TEST_TMP"; }

# hook: run the hook with only TEST_TMP on PATH, and a fake gitleaks when an exit code is given.
hook() {
  if [ $# -gt 0 ]; then
    printf '#!/bin/sh\necho "$@" > "%s/args"\nexit %s\n' "$TEST_TMP" "$1" > "$TEST_TMP/gitleaks"
    chmod +x "$TEST_TMP/gitleaks"
  fi
  run env PATH="$TEST_TMP" /bin/bash "$HOOK"
}

@test "a reported secret blocks the commit" {
  # Fails if the hook lets a commit through when gitleaks reports a secret.
  hook 1
  [ "$status" -eq 1 ] && [ -s "$TEST_TMP/args" ] || { echo "$status: $output"; false; }
}

@test "a clean scan of the staged changes passes" {
  # Fails if a clean scan is blocked, or the scan skips staged changes or prints secrets.
  hook 0
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$(cat "$TEST_TMP/args")" == "git "*"--staged"*"--redact"* ]] || { cat "$TEST_TMP/args"; false; }
}

@test "a machine without gitleaks cannot commit unscanned" {
  # Fails if a missing gitleaks lets the commit through, or the message does not say how to fix it.
  hook
  [ "$status" -eq 1 ] || { echo "$status: $output"; false; }
  [[ "$output" == *"brew install gitleaks"* ]] || { echo "$output"; false; }
}
