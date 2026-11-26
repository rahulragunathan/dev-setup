#!/usr/bin/env bats
#
# Commands that SKILL.md tells the agent to run. Each test names what turns it red. Every run
# uses a fake HOME.

load ../../tests/helpers/plant-python

setup() {
  # A real path from the caller's shell must never reach a fixture (KI-01).
  unset CODE_ROOT CODEX_SKILLS_DIR CLAUDE_CONFIG_DIR
  export TEST_TMP="$(mktemp -d)"
  export HOME="$TEST_TMP/home"
  mkdir -p "$HOME/.claude"
  local here; here="$(cd "$(dirname "$BATS_TEST_FILENAME")" && pwd)"
  SKILL="$(dirname "$here")/SKILL.md"
}

teardown() { [ -n "${TEST_TMP:-}" ] && rm -rf "$TEST_TMP"; }


@test "every python3 command in SKILL.md runs isolated" {
  # Fails if a python3 the skill tells the agent to run lacks -I. The allow-list entries are
  # permission patterns, not commands, so they are left out.
  # Each occurrence is checked, so a line holding one isolated call cannot hide another.
  bad="$(grep -v '"Bash(' "$SKILL" | grep -oE 'python3( +[^ `]+)?' | grep -vx 'python3 -I' || true)"
  [ -z "$bad" ] || { printf 'python3 without -I:\n%s\n' "$bad"; false; }
  [ "$(grep -v '"Bash(' "$SKILL" | grep -oE 'python3 -I' | wc -l | tr -d ' ')" -ge 2 ] || false
}

@test "step 2b's key-scoped edit names isolated Python" {
  # Fails if the ~/.claude.json edit guidance names Python without -I.
  line="$(grep -F 'Background auto-updates ON' "$SKILL")"
  [[ "$line" == *'`python3 -I`'* ]] || false
}

@test "step 2's quiet check never imports from the caller's PYTHONPATH" {
  # Fails if the validation one-liner runs without -I (KI-09), or stops printing valid.
  check="$(grep -F 'Validate after writing' "$SKILL" | grep -o '`python3[^`]*echo invalid; false; }`' | tr -d '`')"
  [ "$(printf '%s\n' "$check" | grep -c .)" -eq 1 ] || false
  echo '{}' > "$HOME/.claude/settings.json"
  plant_python "$TEST_TMP" || false
  out="$(PYTHONPATH="$TEST_TMP/plant" bash -c "$check")"
  [ ! -e "$TEST_TMP/HIJACKED" ] || false
  [ "$out" = valid ] || false
}

@test "step 2c forbids opening the list" {
  # Fails if step 2c stops telling the agent never to open the list to resolve a line number,
  # which would put the private folders' paths into the transcript (KI-10).
  section="$(awk '/^### 2c\./{on=1; next} /^### /{on=0} on' "$SKILL")"
  [ -n "$section" ] || false
  [[ "$section" == *"Never open the list"* ]] || false
}

@test "step 2's quiet check reads the configured folder and prints no path" {
  # Fails if the check reads ~/.claude when CLAUDE_CONFIG_DIR names another folder, prints a path
  # or a traceback when the file is broken, or exits 0 on invalid.
  check="$(grep -F 'Validate after writing' "$SKILL" | grep -o '`python3[^`]*echo invalid; false; }`' | tr -d '`')"
  [ -n "$check" ] || false
  echo '{}' > "$HOME/.claude/settings.json"
  mkdir -p "$TEST_TMP/other"
  printf '{' > "$TEST_TMP/other/settings.json"
  rc=0; out="$(CLAUDE_CONFIG_DIR="$TEST_TMP/other" bash -c "$check" 2>&1)" || rc=$?
  [ "$out" = invalid ] || { echo "got: $out"; false; }
  [ "$rc" -ne 0 ] || { echo "invalid exited 0"; false; }
  out="$(bash -c "$check" 2>&1)"
  [ "$out" = valid ] || false
}

@test "step 1 names the folder the helpers and the quiet check use" {
  # Fails if step 1 sends edits to ~/.claude while the helpers and the check follow
  # CLAUDE_CONFIG_DIR.
  section="$(awk '/^### 1\./{on=1; next} /^### /{on=0} on' "$SKILL")"
  [[ "$section" == *'CLAUDE_CONFIG_DIR'* ]] || false
}

@test "steps 2 and 3 write to the folder step 1 names" {
  # Fails if step 2 names ~/.claude/settings.json outright, or step 3 installs the standards into
  # the default folder while CLAUDE_CONFIG_DIR names another.
  ! grep -qF '### 2. Merge `~/.claude/settings.json`' "$SKILL" || false
  line="$(grep -F 'install-standards.sh" "$CODE_ROOT/dev-setup/standards/core.md"' "$SKILL")"
  [[ "$line" == *'${CLAUDE_CONFIG_DIR:-$HOME/.claude}/CLAUDE.md'* ]] || false
}
