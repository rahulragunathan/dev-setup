#!/usr/bin/env bats
#
# blocked-folders.sh turns a per-machine list of folders into Claude Code deny rules. A broken
# settings.json disables every setting in it, so each test names what turns it red, and every run
# uses a fake HOME. Folder paths here are made up; the real list is the user's own.

setup() {
  # A real path from the caller's shell must never reach a fixture (KI-01).
  unset CODE_ROOT CODEX_SKILLS_DIR CLAUDE_CONFIG_DIR
  export TEST_TMP="$(mktemp -d)"
  export HOME="$TEST_TMP/home"
  unset XDG_CONFIG_HOME CLAUDE_CONFIG_DIR
  export LIST="$HOME/.config/dev-setup/blocked-folders"
  export SETTINGS="$HOME/.claude/settings.json"
  export STATE="$HOME/.claude/blocked-folders.rules"
  local here; here="$(cd "$(dirname "$BATS_TEST_FILENAME")" && pwd)"
  export SCRIPT="$(dirname "$here")/blocked-folders.sh"
  export DRIVE="$TEST_TMP/My Drive"
  mkdir -p "$HOME/.claude" "$(dirname "$LIST")" "$DRIVE/Private A" "$DRIVE/Private B"
  printf '%s\n' "$DRIVE/Private A" "$DRIVE/Private B" > "$LIST"
}

teardown() { [ -n "${TEST_TMP:-}" ] && rm -rf "$TEST_TMP"; }

run_script() { run bash "$SCRIPT" "$@"; }

# The deny list as one rule per line.
deny_rules() { python3 -c 'import json,sys; [print(r) for r in json.load(open(sys.argv[1]))["permissions"]["deny"]]' "$SETTINGS"; }

has_rule() { deny_rules | grep -qxF -- "$1"; }

@test "writes Read and Edit deny rules for each listed folder" {
  echo '{}' > "$SETTINGS"
  run_script
  [ "$status" -eq 0 ]
  has_rule "Read(/$DRIVE/Private A/**)"
  has_rule "Edit(/$DRIVE/Private A/**)"
  has_rule "Read(/$DRIVE/Private B/**)"
  has_rule "Edit(/$DRIVE/Private B/**)"
}

@test "a folder path with spaces appears in its rule unchanged" {
  mkdir -p "$DRIVE/Folder With Spaces/Inner Folder"
  printf '%s\n' "$DRIVE/Folder With Spaces/Inner Folder" > "$LIST"
  [[ "$(cat "$LIST")" == *" "* ]] || false
  run_script
  has_rule "Read(/$DRIVE/Folder With Spaces/Inner Folder/**)"
}

@test "keeps every other key in settings.json" {
  cat > "$SETTINGS" <<'J'
{"model": "opus", "hooks": {"Stop": []}, "permissions": {"allow": ["Read"], "deny": ["Bash(dd:*)"]}}
J
  run_script
  python3 - "$SETTINGS" <<'PY'
import json,sys
s = json.load(open(sys.argv[1]))
assert s["model"] == "opus" and s["hooks"] == {"Stop": []}, s
assert s["permissions"]["allow"] == ["Read"], s
assert "Bash(dd:*)" in s["permissions"]["deny"], s
PY
  has_rule "Read(/$DRIVE/Private B/**)"
}

@test "creates permissions and deny when settings.json has neither" {
  echo '{"model": "opus"}' > "$SETTINGS"
  run_script
  has_rule "Read(/$DRIVE/Private B/**)"
}

@test "creates settings.json when it does not exist" {
  [ ! -e "$SETTINGS" ]
  run_script
  [ "$status" -eq 0 ]
  has_rule "Read(/$DRIVE/Private B/**)"
}

@test "the result is valid JSON" {
  echo '{"model": "opus"}' > "$SETTINGS"
  run_script
  python3 -m json.tool "$SETTINGS" > /dev/null
  has_rule "Edit(/$DRIVE/Private B/**)"
}

# --- reconcile on rerun ------------------------------------------------------------------------

@test "a second run with the same list changes nothing" {
  echo '{"model": "opus"}' > "$SETTINGS"
  run_script
  cp "$SETTINGS" "$TEST_TMP/first.json"
  run_script
  [ "$status" -eq 0 ]
  cmp "$TEST_TMP/first.json" "$SETTINGS"
}

@test "a folder removed from the list loses its rules" {
  run_script
  has_rule "Read(/$DRIVE/Private B/**)"
  printf '%s\n' "$DRIVE/Private A" > "$LIST"
  run_script
  [ "$status" -eq 0 ]
  [ -z "$(deny_rules | grep -F "/Private B/" || true)" ]
  has_rule "Read(/$DRIVE/Private A/**)"
}

@test "the user's own deny rules survive a rerun" {
  cat > "$SETTINGS" <<J
{"permissions": {"deny": ["Bash(dd:*)", "Read(//Users/someone/own-rule/**)"]}}
J
  run_script
  printf '# nothing listed\n' > "$LIST"
  run_script
  has_rule "Bash(dd:*)"
  has_rule "Read(//Users/someone/own-rule/**)"
}

@test "an emptied list removes every managed rule" {
  cat > "$SETTINGS" <<J
{"permissions": {"deny": ["Bash(dd:*)"]}}
J
  run_script
  : > "$LIST"
  run_script
  [ "$status" -eq 0 ]
  [ "$(deny_rules)" = "Bash(dd:*)" ]
}

# --- bad input -----------------------------------------------------------------------------------

@test "invalid settings.json: exits 1 and leaves the file byte-identical" {
  printf '{"permissions": {"deny": [' > "$SETTINGS"
  cp "$SETTINGS" "$TEST_TMP/before"
  run_script
  [ "$status" -eq 1 ]
  [[ "$output" == *"not valid JSON"* ]] || false
  cmp "$TEST_TMP/before" "$SETTINGS"
}

@test "missing list: exits 2, names the file, and keeps existing managed rules" {
  run_script
  has_rule "Read(/$DRIVE/Private B/**)"
  rm "$LIST"
  cp "$SETTINGS" "$TEST_TMP/before"
  run_script
  [ "$status" -eq 2 ]
  [[ "$output" == *"not set up: no list at $LIST"* ]] || false
  cmp "$TEST_TMP/before" "$SETTINGS"
}

@test "empty list: removes the managed rules and warns that nothing is blocked" {
  run_script
  : > "$LIST"
  run_script
  [ "$status" -eq 0 ]
  [[ "$output" == *"warning: the list is empty; no folders are blocked"* ]] || false
  [ -z "$(deny_rules)" ]
}

@test "a listed folder that does not exist is reported and still blocked" {
  printf '%s\n' "$DRIVE/Not Synced Yet" >> "$LIST"
  [ ! -e "$DRIVE/Not Synced Yet" ]
  run_script
  [ "$status" -eq 0 ]
  [[ "$output" == *"missing folder: $DRIVE/Not Synced Yet"* ]] || false
  has_rule "Read(/$DRIVE/Not Synced Yet/**)"
}

@test "comments, blank lines, CRLF, trailing spaces and a trailing slash are handled" {
  printf '# private folders\n\n%s/  \r\n   \n%s\r\n' "$DRIVE/Private B" "$DRIVE/Private A" > "$LIST"
  grep -q $'\r' "$LIST"
  run_script
  [ "$status" -eq 0 ]
  [ "$(deny_rules | sort)" = "$(printf '%s\n' "Edit(/$DRIVE/Private B/**)" "Edit(/$DRIVE/Private A/**)" "Read(/$DRIVE/Private B/**)" "Read(/$DRIVE/Private A/**)" | sort)" ]
}

@test "a relative path is skipped with a warning" {
  printf '%s\n' "Private A" "~/Private" "$DRIVE/Private B" > "$LIST"
  run_script
  [ "$status" -eq 0 ]
  [[ "$output" == *"warning: skipped, not an absolute path: Private A"* ]] || false
  [[ "$output" == *"warning: skipped, not an absolute path: ~/Private"* ]] || false
  [ "$(deny_rules | sort)" = "$(printf '%s\n' "Edit(/$DRIVE/Private B/**)" "Read(/$DRIVE/Private B/**)" | sort)" ]
}

# --- review fixes --------------------------------------------------------------------------------

@test "a lost record of managed rules is reported, not silently adopted" {
  run_script
  rm "$STATE"
  run_script
  [ "$status" -eq 0 ]
  [[ "$output" == *"warning: no record of the rules this script wrote"* ]] || false
}

# A sitecustomize.py on PYTHONPATH that leaves a marker when Python imports it. Python without -I
# reads PYTHONPATH and imports it at startup, whatever the program imports itself.
plant_python() {
  mkdir -p "$1/plant"
  printf 'open(%s, "w").close()\n' "'$1/HIJACKED'" > "$1/plant/sitecustomize.py"
  # The fixture must carry the property: unisolated Python does import it.
  PYTHONPATH="$1/plant" python3 -c pass && [ -e "$1/HIJACKED" ] && rm "$1/HIJACKED"
}

@test "python never imports from the caller's PYTHONPATH" {
  # Fails if the helper's Python runs without -I, so a planted module on PYTHONPATH runs with the
  # setup process's access to settings.json (KI-09).
  plant_python "$TEST_TMP" || false
  echo '{}' > "$SETTINGS"
  PYTHONPATH="$TEST_TMP/plant" run bash "$SCRIPT"
  [ ! -e "$TEST_TMP/HIJACKED" ] || false
  [ "$status" -eq 0 ] || false
  has_rule "Read(/$DRIVE/Private A/**)"
}

@test "the caller's CODE_ROOT, CODEX_SKILLS_DIR and CLAUDE_CONFIG_DIR never reach a test" {
  # Fails if setup keeps a real path from the shell running the suite. The variables are
  # seeded, then this suite's own setup runs again in a subshell, with its own teardown.
  run bash -c "$(declare -f setup teardown)"'
    export CODE_ROOT=/nonexistent/code CODEX_SKILLS_DIR=/nonexistent/codex CLAUDE_CONFIG_DIR=/nonexistent/claude
    setup >/dev/null 2>&1 || exit 3
    left="${CODE_ROOT:-}${CODEX_SKILLS_DIR:-}${CLAUDE_CONFIG_DIR:-}"
    teardown || exit 4
    [ -z "$left" ]'
  [ "$status" -eq 0 ]
}
