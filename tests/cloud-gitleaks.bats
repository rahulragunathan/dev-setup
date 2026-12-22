#!/usr/bin/env bats
#
# The gitleaks half of the cloud setup script in claude-setup step 4b. It is extracted from
# SKILL.md and run with a fake download and a fake `install`, so nothing reaches the network or
# /usr/local/bin. Each test names what turns it red.

setup() {
  export TEST_TMP="$(mktemp -d)"
  export HOME="$TEST_TMP/home"
  export GIT_CONFIG_GLOBAL="$TEST_TMP/gitconfig" GIT_CONFIG_NOSYSTEM=1 GIT_ALLOW_PROTOCOL=file
  mkdir -p "$HOME" "$TEST_TMP/bin"
  : > "$GIT_CONFIG_GLOBAL"
  local here; here="$(cd "$(dirname "$BATS_TEST_FILENAME")" && pwd)"
  WHOLE="$TEST_TMP/whole.sh"
  awk '/^# fence: cloud-gitleaks$/ {on=1; next} on && /^```/ {exit} on' \
    "$(dirname "$here")/claude-setup/SKILL.md" > "$WHOLE"
  [ -s "$WHOLE" ] || { echo "no cloud-gitleaks fence in SKILL.md"; return 1; }
  # The download is a fixture archive, so the pinned checksum is swapped for the fixture's.
  printf '#!/bin/sh\necho fake gitleaks\n' > "$TEST_TMP/gitleaks"
  tar -czf "$TEST_TMP/fixture.tgz" -C "$TEST_TMP" gitleaks
  local sha; sha="$(sha256sum "$TEST_TMP/fixture.tgz" | cut -d' ' -f1)"
  [ "$(grep -cE '[0-9a-f]{64}' "$WHOLE")" -eq 1 ] || { echo "expected one pinned checksum"; return 1; }
  sed -E "s/[0-9a-f]{64}/$sha/" "$WHOLE" > "$WHOLE.new" && mv "$WHOLE.new" "$WHOLE"
  SNIPPET="$TEST_TMP/snippet.sh"
  awk '/^# fence: cloud-standards$/ {exit} {print}' "$WHOLE" > "$SNIPPET"
  cat > "$TEST_TMP/bin/curl" <<'S'
#!/bin/sh
while [ $# -gt 0 ]; do [ "$1" = -o ] && out="$2"; shift; done
cp "$TEST_TMP/fixture.tgz" "$out"
S
  cat > "$TEST_TMP/bin/install" <<'S'
#!/bin/sh
for last; do :; done
echo "$last" > "$TEST_TMP/installed"
S
  chmod +x "$TEST_TMP/bin/curl" "$TEST_TMP/bin/install"
  export PATH="$TEST_TMP/bin:$PATH"
}

teardown() { [ -n "${TEST_TMP:-}" ] && rm -rf "$TEST_TMP"; }

@test "installs gitleaks and turns on each repo's .githooks" {
  # Fails if the binary lands off the PATH, or a commit in a cloud session runs no hook.
  run bash "$SNIPPET"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(cat "$TEST_TMP/installed")" = /usr/local/bin/gitleaks ] || false
  [ "$(git config --global core.hooksPath)" = .githooks ] || false
}

@test "a download that fails its checksum is not installed and leaves the hook off" {
  # Fails if a tampered archive is installed; if the hook is on without gitleaks, which blocks
  # every commit; or if the failure is silent or stops the session from starting.
  echo tampered >> "$TEST_TMP/fixture.tgz"
  run bash "$SNIPPET"
  [ "$status" -eq 0 ] || false
  [ ! -e "$TEST_TMP/installed" ] || false
  [ -z "$(git config --global core.hooksPath)" ] || false
  [[ "$output" == *"gitleaks was not set up"* ]] || false
}

@test "the whole script still fails when the standards cannot be fetched" {
  # Fails if the gitleaks half, which always succeeds, runs last and hides that failure.
  git config --global url."$TEST_TMP/missing.git".insteadOf https://github.com/rahulragunathan/dev-setup
  run bash "$WHOLE"
  [ -e "$TEST_TMP/installed" ] || false
  [ "$status" -ne 0 ] || false
}
