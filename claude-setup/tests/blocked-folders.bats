#!/usr/bin/env bats
#
# blocked-folders.sh turns a per-machine list of folders into Claude Code deny rules. A broken
# settings.json disables every setting in it, so each test names what turns it red, and every run
# uses a fake HOME. Folder paths here are made up; the real list is the user's own.

load ../../tests/helpers/plant-python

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
  # Red if it claims nothing is blocked while the earlier rules are still in place.
  [[ "$output" == *"deny rules from an earlier run are kept"* ]] || false
  [[ "$output" != *"no folders are blocked"* ]] || false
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
  [[ "$output" == *"missing folder: list line 3"* ]] || false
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
  [[ "$output" == *"warning: skipped list line 1, not an absolute path"* ]] || false
  [[ "$output" == *"warning: skipped list line 2, not an absolute path"* ]] || false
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

# --- no private paths in the output (KI-10) and input checks -------------------------------------

MARK=ZQ7-PRIVATE

@test "no output names a listed folder" {
  # Fails if any added, missing, skipped, pattern-character or removed line prints a folder's
  # path (KI-10).
  mkdir -p "$DRIVE/A $MARK"
  printf '# private\n\n%s\n%s\n%s\n%s\n' "$DRIVE/A $MARK" "$DRIVE/Missing $MARK" "rel $MARK" \
    "$DRIVE/Star*$MARK" > "$LIST"
  grep -q "$MARK" "$LIST"
  echo '{}' > "$SETTINGS"
  run_script
  [ "$status" -eq 0 ] || false
  first="$output"
  [[ "$first" == *"added:"* && "$first" == *"missing folder:"* && "$first" == *"skipped"* ]] || false
  printf '%s\n' "$DRIVE/Private A" > "$LIST"
  run_script
  [[ "$output" == *"removed:"* ]] || false
  [[ "$first$output" != *"$MARK"* ]] || false
}

@test "no message names the settings file or the ownership record" {
  # Fails if an error or warning prints the settings or record path, here under a marked folder.
  dir="$DRIVE/Config $MARK"; mkdir -p "$dir"
  printf '{' > "$dir/settings.json"
  run bash "$SCRIPT" --settings "$dir/settings.json"
  [ "$status" -eq 1 ] || false
  [[ "$output" == *"not valid JSON"* ]] || false
  [[ "$output" != *"$MARK"* ]] || false
  echo '{}' > "$dir/settings.json"
  bash "$SCRIPT" --settings "$dir/settings.json" >/dev/null
  rm "$dir/blocked-folders.rules"
  run bash "$SCRIPT" --settings "$dir/settings.json"
  [[ "$output" == *"warning: no record"* ]] || false
  [[ "$output" != *"$MARK"* ]] || false
}

@test "added and removed are counted by list line" {
  # Fails if added rules are not grouped by the file line of their folder, counting comments and
  # blank lines, or removed rules are not one count.
  printf '# private\n\n%s\n%s\n' "$DRIVE/Private A" "$DRIVE/Private B" > "$LIST"
  echo '{}' > "$SETTINGS"
  run_script
  [[ "$output" == *"added: 2 rules (list line 3)"* ]] || false
  [[ "$output" == *"added: 2 rules (list line 4)"* ]] || false
  printf '# private\n\n%s\n' "$DRIVE/Private A" > "$LIST"
  run_script
  [[ "$output" == *"removed: 2 rules no longer listed"* ]] || false
}

@test "a path with a pattern character is not blocked and is named by line" {
  # Fails if a folder name holding * becomes a rule, which would match other folders too.
  mkdir -p "$DRIVE/Star*Dir"
  printf '%s\n%s\n' "$DRIVE/Private A" "$DRIVE/Star*Dir" > "$LIST"
  run_script
  [ "$status" -eq 0 ] || false
  [[ "$output" == *"warning: list line 2 not blocked: its path holds a pattern character"* ]] || false
  [ -z "$(deny_rules | grep -F 'Star' || true)" ] || false
  has_rule "Read(/$DRIVE/Private A/**)"
}

@test "a line naming the root folder is skipped, and later runs still work" {
  # Fails if / gets a rule the record check then rejects, which would stop every later run.
  printf '%s\n%s\n%s\n' "/" "//." "$DRIVE/Private A" > "$LIST"
  run_script
  [ "$status" -eq 0 ] || false
  [[ "$output" == *"warning: skipped list line 1, the root folder"* ]] || false
  [[ "$output" == *"warning: skipped list line 2, the root folder"* ]] || false
  run_script
  [ "$status" -eq 0 ] || false
  [ -z "$(deny_rules | grep -F '(///' || true)" ] || false
}

@test "a list or record that is not UTF-8 is refused cleanly" {
  # Fails if a decode error ends the run with a traceback, which can print a path.
  printf '/Users/caf\xe9\n' > "$LIST"
  run_script
  [ "$status" -eq 1 ] || false
  [[ "$output" == *"error: the list is not UTF-8 text; nothing changed"* ]] || false
  [[ "$output" != *"Traceback"* ]] || false
  printf '%s\n' "$DRIVE/Private A" > "$LIST"
  printf '\xff\n' > "$STATE"
  run_script
  [ "$status" -eq 1 ] || false
  [[ "$output" == *"error: the ownership record is not UTF-8 text; nothing changed"* ]] || false
}

@test "the settings file keeps its mode" {
  # Fails if the replace leaves the settings file with the temp file's 0600 mode.
  echo '{}' > "$SETTINGS"
  chmod 644 "$SETTINGS"
  run_script
  [ "$status" -eq 0 ] || false
  [ "$(python3 -c 'import os,sys; print(oct(os.stat(sys.argv[1]).st_mode & 0o777))' "$SETTINGS")" = 0o644 ] || false
}

@test "a folder path is normalised" {
  # Fails if . or .. segments or a doubled slash reach the rule.
  printf '%s\n' "$DRIVE//Private A/./sub/.." > "$LIST"
  run_script
  has_rule "Read(/$DRIVE/Private A/**)"
}

@test "a symlinked settings file is written through" {
  # Fails if the replace swaps the link for a regular file, cutting it off from its target.
  mkdir -p "$TEST_TMP/dotfiles"
  echo '{}' > "$TEST_TMP/dotfiles/settings.json"
  ln -s "$TEST_TMP/dotfiles/settings.json" "$SETTINGS"
  run_script
  [ "$status" -eq 0 ] || false
  [ -L "$SETTINGS" ] || false
  grep -qF "Read(/$DRIVE/Private A/**)" "$TEST_TMP/dotfiles/settings.json"
}

@test "a settings target that is not a regular file is refused" {
  # Fails if a directory at the settings path is written into or replaced.
  mkdir "$SETTINGS"
  run_script
  [ "$status" -eq 1 ] || false
  [[ "$output" == *"error: the settings file is not a regular file; nothing changed"* ]] || false
  [ -d "$SETTINGS" ]
}

@test "a record line that is not a managed rule is refused" {
  # Fails if a substituted record makes the script remove a rule it never wrote.
  echo '{"permissions": {"deny": ["Bash(rm:*)"]}}' > "$SETTINGS"
  printf 'Bash(rm:*)\n' > "$STATE"
  cp "$SETTINGS" "$TEST_TMP/before"
  run_script
  [ "$status" -eq 1 ] || false
  [[ "$output" == *"error: the ownership record holds a line this script never writes; nothing changed"* ]] || false
  cmp "$TEST_TMP/before" "$SETTINGS"
}

@test "the list, settings and record must differ" {
  # Fails if the settings path may be the list itself, so the writes overwrite the list.
  cp "$LIST" "$TEST_TMP/list-before"
  run bash "$SCRIPT" --settings "$LIST"
  [ "$status" -eq 1 ] || false
  [[ "$output" == *"must be three different files"* ]] || false
  cmp "$TEST_TMP/list-before" "$LIST"
}

@test "a deny entry that is not a string is kept as the user's" {
  # Fails if a JSON object in the deny list crashes the run or is dropped.
  echo '{"permissions": {"deny": [{"odd": 1}]}}' > "$SETTINGS"
  run_script
  [ "$status" -eq 0 ] || false
  python3 -c 'import json,sys; d=json.load(open(sys.argv[1]))["permissions"]["deny"]; sys.exit(0 if {"odd": 1} in d else 1)' "$SETTINGS"
}

# --- concurrent edits and interrupted runs (KI-11) -----------------------------------------------
# hook.py runs the module with checkpoint() replaced, so a test can edit the settings file, stop the
# process, or wait, at one named stage of a run.

run_hooked() {
  local here; here="$(cd "$(dirname "$BATS_TEST_FILENAME")" && pwd)"
  run python3 -I "$here/hook.py" "$(dirname "$here")/blocked_folders.py" "$@" -- "$LIST" "$SETTINGS"
}

# Write a hook script that adds deny rule $2 to the settings file: once (on the first call) or
# always (a distinct rule each call). Each call also saves a copy of what it left.
edit_hook() {
  cat > "$TEST_TMP/edit.py" <<PY
import json, shutil
if "$1" == "always" or call == 1:
    rule = "$2" if "$1" == "once" else "Bash(hand-edit-%d:*)" % call
    try:
        s = json.load(open("$SETTINGS"))
    except FileNotFoundError:
        s = {}
    s.setdefault("permissions", {}).setdefault("deny", []).append(rule)
    json.dump(s, open("$SETTINGS", "w"))
    shutil.copy("$SETTINGS", "$TEST_TMP/last.json")
PY
}

# How many times stage $1 was reached; 0 when no stage ever was.
calls() { if [ -f "$TEST_TMP/calls" ]; then grep -c "^$1\$" "$TEST_TMP/calls" || true; else echo 0; fi; }
no_temp_files() { [ -z "$(ls -A "$HOME/.claude" | grep '^\.blocked-folders\.' || true)" ]; }

@test "a concurrent edit survives and the helper's change still lands" {
  # Fails if the helper writes over an edit made after it read the settings file (KI-11).
  echo '{}' > "$SETTINGS"
  edit_hook once 'Bash(hand-edit:*)'
  run_hooked before-compare=run:"$TEST_TMP/edit.py"
  [ "$status" -eq 0 ] || false
  [ "$(calls before-compare)" -eq 2 ] || false
  has_rule 'Bash(hand-edit:*)'
  has_rule "Read(/$DRIVE/Private A/**)"
}

@test "an edit on every attempt is refused with exit 3" {
  # Fails if the helper replaces a file that keeps changing, or leaves a temp file behind.
  mkdir -p "$DRIVE/A $MARK"
  printf '%s\n' "$DRIVE/A $MARK" > "$LIST"
  grep -q "$MARK" "$LIST"
  echo '{}' > "$SETTINGS"
  edit_hook always
  run_hooked before-compare=run:"$TEST_TMP/edit.py"
  [ "$status" -eq 3 ] || false
  [ "$(calls before-compare)" -eq 3 ] || false
  [[ "$output" == *"error: the settings file changed while running; nothing changed, rerun"* ]] || false
  [[ "$output" != *"$MARK"* ]] || false
  cmp "$TEST_TMP/last.json" "$SETTINGS"
  [ ! -e "$STATE" ] || false
  no_temp_files || false
}

# Run list A normally, then list B with a stop at stage $1.
interrupted_run() {
  echo '{"permissions": {"deny": ["Bash(dd:*)"]}}' > "$SETTINGS"
  printf '%s\n' "$DRIVE/Private A" > "$LIST"
  bash "$SCRIPT" >/dev/null
  printf '%s\n' "$DRIVE/Private B" > "$LIST"
  run_hooked "$1"=stop
  [ "$status" -eq 9 ] || false
}

@test "a stop between the two writes leaves the new rules in place" {
  # Fails if a run that stopped after its settings write, before its record write, has its new
  # rules removed later: a rule the record never named is never removed.
  interrupted_run after-settings
  : > "$LIST"
  run_script
  [ "$status" -eq 0 ] || false
  has_rule "Read(/$DRIVE/Private B/**)"
  has_rule 'Bash(dd:*)'
}

@test "an interrupted run followed by a hand edit keeps the new rules" {
  # Fails if a hand edit after a stopped run lets a later run remove the stopped run's new rules,
  # which the record never named.
  interrupted_run after-settings
  python3 -c 'import json,sys; p=sys.argv[1]; s=json.load(open(p)); s["permissions"]["deny"].append("Bash(later:*)"); json.dump(s, open(p,"w"))' "$SETTINGS"
  : > "$LIST"
  run_script
  [ "$status" -eq 0 ] || false
  has_rule "Read(/$DRIVE/Private B/**)"
  has_rule 'Bash(later:*)'
  has_rule 'Bash(dd:*)'
}

@test "a wanted rule added during the run stays the user's" {
  # Fails if a retry counts a wanted rule the user added mid-run as one the script wrote.
  echo '{}' > "$SETTINGS"
  edit_hook once "Read(/$DRIVE/Private A/**)"
  run_hooked before-compare=run:"$TEST_TMP/edit.py"
  [ "$status" -eq 0 ] || false
  ! grep -qxF "Read(/$DRIVE/Private A/**)" "$STATE" || false
  : > "$LIST"
  run_script
  has_rule "Read(/$DRIVE/Private A/**)"
  [ -z "$(deny_rules | grep -F "Edit(/$DRIVE/Private A/**)" || true)" ] || false
}

@test "two runs at once both finish and the record is complete" {
  # Fails if a second run interleaves with the first, so a managed rule ends up unrecorded.
  echo '{}' > "$SETTINGS"
  local here; here="$(cd "$(dirname "$BATS_TEST_FILENAME")" && pwd)"
  python3 -I "$here/hook.py" "$(dirname "$here")/blocked_folders.py" \
    before-compare=wait:"$TEST_TMP/go" -- "$LIST" "$SETTINGS" > "$TEST_TMP/run1.out" 2>&1 &
  first=$!
  for _ in $(seq 100); do [ "$(calls before-compare)" -ge 1 ] && break; sleep 0.05; done
  [ "$(calls before-compare)" -ge 1 ] || { kill "$first"; false; }
  bash "$SCRIPT" > "$TEST_TMP/run2.out" 2>&1 &
  second=$!
  sleep 1
  touch "$TEST_TMP/go"
  wait "$first" || false
  wait "$second" || false
  for rule in "Read(/$DRIVE/Private A/**)" "Edit(/$DRIVE/Private B/**)"; do
    has_rule "$rule"
    grep -qxF "$rule" "$STATE" || { echo "unrecorded: $rule"; false; }
  done
}

@test "a concurrent edit that breaks the JSON ends in exit 1" {
  # Fails if the retry writes over a file the editor left invalid.
  echo '{}' > "$SETTINGS"
  printf 'if call == 1:\n    open("%s", "w").write("{")\n' "$SETTINGS" > "$TEST_TMP/edit.py"
  run_hooked before-compare=run:"$TEST_TMP/edit.py"
  [ "$status" -eq 1 ] || false
  [ "$(cat "$SETTINGS")" = '{' ] || false
  no_temp_files || false
}

@test "a settings file created mid-run is not overwritten" {
  # Fails if the helper replaces a settings file that appeared after it found none.
  [ ! -e "$SETTINGS" ]
  edit_hook once 'Bash(hand-edit:*)'
  run_hooked before-compare=run:"$TEST_TMP/edit.py"
  [ "$status" -eq 0 ] || false
  has_rule 'Bash(hand-edit:*)'
  has_rule "Read(/$DRIVE/Private A/**)"
}

@test "nothing to change writes nothing" {
  # Guard: fails if a run with nothing to change rewrites the settings file, which would also
  # make a busy file block it.
  echo '{}' > "$SETTINGS"
  bash "$SCRIPT" >/dev/null
  cp "$SETTINGS" "$TEST_TMP/before"
  inode="$(ls -i "$SETTINGS" | awk '{print $1}')"
  edit_hook always
  run_hooked before-compare=run:"$TEST_TMP/edit.py"
  [ "$status" -eq 0 ] || false
  [ "$(calls before-compare)" -eq 0 ] || false
  cmp "$TEST_TMP/before" "$SETTINGS"
  [ "$(ls -i "$SETTINGS" | awk '{print $1}')" = "$inode" ] || false
}

@test "a user's dotfile named like the temp files survives" {
  # Fails if the script deletes any file in the folder by its name, as a stale-temp sweep would.
  touch "$HOME/.claude/.blocked-folders.backup"
  echo '{}' > "$SETTINGS"
  run_script
  [ "$status" -eq 0 ] || false
  [ -e "$HOME/.claude/.blocked-folders.backup" ] || false
}

@test "a list line holding a control character is not blocked, and nothing crashes" {
  # Fails if a NUL in a list line ends the run with a traceback, or a control character reaches
  # a rule.
  printf '%s\000x\n%s\n' "$DRIVE/Nul" "$DRIVE/Private A" > "$LIST"
  [ "$(tr -cd '\000' < "$LIST" | wc -c | tr -d ' ')" -eq 1 ] || false
  run_script
  [ "$status" -eq 0 ] || false
  [[ "$output" == *"warning: list line 1 not blocked: its path holds a control character"* ]] || false
  [[ "$output" != *"Traceback"* ]] || false
  has_rule "Read(/$DRIVE/Private A/**)"
}

@test "a missing option value is a usage error" {
  # Fails if --list or --settings without a value exits 1 with bash's message, which names the
  # script's path, instead of the usage line and 64.
  for opt in --list --settings; do
    run bash "$SCRIPT" "$opt"
    [ "$status" -eq 64 ] || { echo "$opt: $status"; false; }
    [[ "$output" == *"usage: blocked-folders.sh"* ]] || false
  done
}

@test "an inherited CDPATH does not move the script's own folder" {
  # Fails if the wrapper's cd follows CDPATH on a relative invocation and finds no module.
  mkdir -p "$TEST_TMP/cdp/claude-setup"
  echo '{}' > "$SETTINGS"
  run bash -c 'cd "$1" && CDPATH="$2" bash claude-setup/blocked-folders.sh' _ \
    "$(dirname "$(dirname "$SCRIPT")")" "$TEST_TMP/cdp"
  [ "$status" -eq 0 ] || false
  has_rule "Read(/$DRIVE/Private A/**)"
}

@test "a settings file holding non-ASCII text, with nothing to change, is left alone" {
  # Fails if the no-op is judged by bytes, so a file whose formatting differs from the script's
  # own (here raw UTF-8 that json.dumps would escape) is rewritten on every run.
  printf '%s\n' "$DRIVE/Private A" > "$LIST"
  echo '{}' > "$SETTINGS"
  bash "$SCRIPT" >/dev/null
  python3 -c 'import json,sys; p=sys.argv[1]; s=json.load(open(p)); s["note"]="café"; open(p,"w").write(json.dumps(s, ensure_ascii=False))' "$SETTINGS"
  grep -q 'café' "$SETTINGS"
  cp "$SETTINGS" "$TEST_TMP/before"
  inode="$(ls -i "$SETTINGS" | awk '{print $1}')"
  run_script
  [ "$status" -eq 0 ] || false
  cmp "$TEST_TMP/before" "$SETTINGS"
  [ "$(ls -i "$SETTINGS" | awk '{print $1}')" = "$inode" ] || false
}

@test "a record write that fails after the settings landed says so" {
  # Fails if a failure after the settings rename is reported as an ordinary file error, which step
  # 2c reads as nothing changed.
  echo '{}' > "$SETTINGS"
  printf 'import os\nos.makedirs("%s/x", exist_ok=True)\n' "$STATE" > "$TEST_TMP/block.py"
  run_hooked after-settings=run:"$TEST_TMP/block.py"
  [ "$status" -eq 1 ] || false
  [[ "$output" == *"error: the settings file was updated, but the ownership record could not be written; rerun"* ]] || false
  has_rule "Read(/$DRIVE/Private A/**)"
}

@test "runs through a linked folder, as bootstrap installs it" {
  # Fails if the script cannot find its module when run from ~/.claude/skills/claude-setup, which
  # reaches it through folder links.
  ln -s "$(dirname "$SCRIPT")" "$TEST_TMP/linked"
  [ -L "$TEST_TMP/linked" ]
  echo '{}' > "$SETTINGS"
  run bash -c 'cd / && bash "$1"' _ "$TEST_TMP/linked/blocked-folders.sh"
  [ "$status" -eq 0 ] || false
  has_rule "Read(/$DRIVE/Private A/**)"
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
