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
  bad="$(grep -n 'python3' "$SKILL" | grep -v '"Bash(' | grep -v 'python3 -I' || true)"
  [ -z "$bad" ] || { printf 'python3 without -I:\n%s\n' "$bad"; false; }
  grep -q 'python3' "$SKILL"
}

@test "step 2b sets autoUpdates through the helper, never by hand" {
  # Fails if step 2b tells the agent to edit ~/.claude.json itself, as with jq, which prints the
  # file's tokens or empties it (KI-26), or stops calling the helper.
  step="$(awk '/^### 2b\./{p=1} /^### 2c\./{p=0} p' "$SKILL")"
  [[ "$step" == *'set-auto-updates.sh'* ]] || false
  [[ "$step" != *'`jq`'* ]] || false
}

@test "step 2's quiet check never imports from the caller's PYTHONPATH" {
  # Fails if the validation one-liner runs without -I (KI-09), or stops printing valid.
  check="$(grep -F 'Validate after writing' "$SKILL" | grep -o '`python3[^`]*&& echo valid`' | tr -d '`')"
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
