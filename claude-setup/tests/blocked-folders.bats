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

@test "a folder removed from the list keeps its rules, and the run reports them" {
  # Fails if a run removes a deny rule, or stops saying how many rules came from folders no longer
  # listed. Removal is by hand: no run can prove a rule is still its own.
  run_script
  printf '%s\n' "$DRIVE/Private A" > "$LIST"
  run_script
  [ "$status" -eq 0 ] || false
  has_rule "Read(/$DRIVE/Private B/**)"
  [[ "$output" == *"warning: 2 rules from folders no longer listed are still in the settings file; remove them by hand if you no longer want them"* ]] || false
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

@test "an emptied list removes no rule" {
  # Fails if an empty list deletes the rules earlier runs added.
  cat > "$SETTINGS" <<J
{"permissions": {"deny": ["Bash(dd:*)"]}}
J
  run_script
  : > "$LIST"
  run_script
  [ "$status" -eq 0 ] || false
  has_rule 'Bash(dd:*)'
  has_rule "Read(/$DRIVE/Private A/**)"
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
  [[ "$output" == *"not set up: no list at the list path"* ]] || false
  [[ "$output" != *"$LIST"* ]] || false
  cmp "$TEST_TMP/before" "$SETTINGS"
}

@test "empty list: warns that no listed folder is blocked" {
  run_script
  : > "$LIST"
  run_script
  [ "$status" -eq 0 ] || false
  [[ "$output" == *"warning: the list is empty; no folders are blocked"* ]] || false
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

# --- no private paths in the output (KI-10) and input checks -------------------------------------

MARK=ZQ7-PRIVATE

@test "no output names a listed folder" {
  # Fails if any added, missing, skipped, pattern-character or left-over line prints a folder's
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
  [[ "$output" == *"no longer listed"* ]] || false
  [[ "$first$output" != *"$MARK"* ]] || false
}

@test "no message names the settings file or the record" {
  # Fails if an error or warning prints the settings or record path, here under a marked folder.
  dir="$DRIVE/Config $MARK"; mkdir -p "$dir"
  printf '{' > "$dir/settings.json"
  run bash "$SCRIPT" --settings "$dir/settings.json"
  [ "$status" -eq 1 ] || false
  [[ "$output" == *"not valid JSON"* ]] || false
  [[ "$output" != *"$MARK"* ]] || false
  printf '\377\n' > "$dir/blocked-folders.rules"
  echo '{}' > "$dir/settings.json"
  run bash "$SCRIPT" --settings "$dir/settings.json"
  [[ "$output" == *"the record is not UTF-8"* ]] || false
  [[ "$output" != *"$MARK"* ]] || false
}

@test "added and left-over rules are counted by list line" {
  # Fails if added rules are not grouped by the file line of their folder, counting comments and
  # blank lines, or left-over rules are not one count.
  printf '# private\n\n%s\n%s\n' "$DRIVE/Private A" "$DRIVE/Private B" > "$LIST"
  echo '{}' > "$SETTINGS"
  run_script
  [[ "$output" == *"added: 2 rules (list line 3)"* ]] || false
  [[ "$output" == *"added: 2 rules (list line 4)"* ]] || false
  printf '# private\n\n%s\n' "$DRIVE/Private A" > "$LIST"
  run_script
  [[ "$output" == *"warning: 2 rules from folders no longer listed are still in the settings file"* ]] || false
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
  [[ "$output" == *"error: the record is not UTF-8 text; nothing changed"* ]] || false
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
  # Fails if a . segment, a doubled slash or a trailing slash reaches the rule.
  printf '%s\n' "$DRIVE//Private A/./" > "$LIST"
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

@test "the list, settings and record must differ" {
  # Fails if the settings path may be the list itself, so the writes overwrite the list.
  cp "$LIST" "$TEST_TMP/list-before"
  run bash "$SCRIPT" --settings "$LIST"
  [ "$status" -eq 1 ] || false
  [[ "$output" == *"must be different files"* ]] || false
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
# No staged copy of the settings is left, in the staging folder or beside it.
no_temp_files() {
  [ -z "$(ls -A "$HOME/.claude/.blocked-folders.staging" 2>/dev/null || true)" ] &&
    [ -z "$(ls -A "$HOME/.claude" | grep -E '^\.blocked-folders\.tmp' || true)" ]
}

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

@test "two runs at once both finish and the record is complete" {
  # Fails if a second run interleaves with the first, so a managed rule ends up unrecorded.
  echo '{}' > "$SETTINGS"
  local here; here="$(cd "$(dirname "$BATS_TEST_FILENAME")" && pwd)"
  python3 -I "$here/hook.py" "$(dirname "$here")/blocked_folders.py" \
    before-compare=wait:"$TEST_TMP/go" -- "$LIST" "$SETTINGS" > "$TEST_TMP/run1.out" 2>&1 &
  first=$!
  for _ in $(seq 100); do [ "$(calls before-compare)" -ge 1 ] && break; sleep 0.05; done
  [ "$(calls before-compare)" -ge 1 ] || { kill "$first"; false; }
  python3 -I "$here/hook.py" "$(dirname "$here")/blocked_folders.py" \
    -- "$LIST" "$SETTINGS" > "$TEST_TMP/run2.out" 2>&1 &
  second=$!
  # The second run found the lock taken, so it is waiting for the first to release it.
  for _ in $(seq 200); do [ "$(calls lock-busy)" -ge 1 ] && break; sleep 0.05; done
  [ "$(calls lock-busy)" -eq 1 ] || { echo "second run did not wait"; false; }
  [ "$(calls after-lock)" -eq 1 ] || false
  touch "$TEST_TMP/go"
  wait "$first" || false
  wait "$second" || false
  expected="$(printf '%s\n' "Read(/$DRIVE/Private A/**)" "Edit(/$DRIVE/Private A/**)" \
    "Read(/$DRIVE/Private B/**)" "Edit(/$DRIVE/Private B/**)" | sort)"
  [ "$(sort "$STATE")" = "$expected" ] || false
  [ "$(deny_rules | sort)" = "$expected" ] || false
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

# --- pass-1 phase review: the record protocol and inputs ------------------------------------------

@test "the temp sweep leaves the user's own dotfiles alone" {
  # Fails if the sweep of stale temp files deletes any file whose name merely starts the same.
  touch "$HOME/.claude/.blocked-folders.backup"
  echo '{}' > "$SETTINGS"
  run_script
  [ "$status" -eq 0 ] || false
  [ -e "$HOME/.claude/.blocked-folders.backup" ] || false
}

@test "a list at a sidecar path is refused" {
  # Fails if the list may be the lock or the record spelled in another case, so a write lands on
  # the list.
  echo '{}' > "$SETTINGS"
  for name in blocked-folders.lock Blocked-Folders.RULES; do
    cp "$LIST" "$HOME/.claude/$name"
    cp "$LIST" "$TEST_TMP/before"
    run bash "$SCRIPT" --list "$HOME/.claude/$name"
    [ "$status" -eq 1 ] || { echo "accepted: $name"; false; }
    [[ "$output" == *"must be different files"* ]] || false
    cmp "$TEST_TMP/before" "$HOME/.claude/$name"
    rm -f "$HOME/.claude/$name"
  done
}

@test "the list is read under the lock" {
  # Fails if a run reads the list before it waits for the lock, so it applies a list that
  # changed while it waited.
  echo '{}' > "$SETTINGS"
  printf '%s\n' "$DRIVE/Private A" > "$LIST"
  local here; here="$(cd "$(dirname "$BATS_TEST_FILENAME")" && pwd)"
  python3 -I "$here/hook.py" "$(dirname "$here")/blocked_folders.py" \
    before-compare=wait:"$TEST_TMP/go" -- "$LIST" "$SETTINGS" > "$TEST_TMP/run1.out" 2>&1 &
  first=$!
  for _ in $(seq 100); do [ "$(calls before-compare)" -ge 1 ] && break; sleep 0.05; done
  python3 -I "$here/hook.py" "$(dirname "$here")/blocked_folders.py" \
    -- "$LIST" "$SETTINGS" > "$TEST_TMP/run2.out" 2>&1 &
  second=$!
  for _ in $(seq 200); do [ "$(calls lock-busy)" -ge 1 ] && break; sleep 0.05; done
  [ "$(calls lock-busy)" -eq 1 ] || false
  printf '%s\n' "$DRIVE/Private B" > "$LIST"
  touch "$TEST_TMP/go"
  wait "$first" || false
  wait "$second" || false
  has_rule "Read(/$DRIVE/Private B/**)"
  [[ "$(cat "$TEST_TMP/run2.out")" == *"added: 2 rules (list line 1)"* ]] || false
}

@test "another settings file in the folder has its own record" {
  # Fails if a run against a second settings file shares the default file's record, so a later
  # run against the default removes a rule the user wrote there.
  echo '{}' > "$HOME/.claude/other.json"
  printf '%s\n' "$DRIVE/Private A" > "$LIST"
  bash "$SCRIPT" --settings "$HOME/.claude/other.json" >/dev/null
  [ -e "$HOME/.claude/blocked-folders.other.json.rules" ] || false
  echo "{\"permissions\": {\"deny\": [\"Read(/$DRIVE/Private A/**)\"]}}" > "$SETTINGS"
  : > "$LIST"
  run_script
  has_rule "Read(/$DRIVE/Private A/**)"
}

@test "a differently formatted file with nothing to change is left alone" {
  # Fails if the decision to write compares formatting instead of the rules, so an editor's
  # compact file is rewritten, or an empty list creates a settings file.
  echo '{}' > "$SETTINGS"
  bash "$SCRIPT" >/dev/null
  python3 -c 'import json,sys; p=sys.argv[1]; s=json.load(open(p)); json.dump(s, open(p,"w"), separators=(",",":"))' "$SETTINGS"
  cp "$SETTINGS" "$TEST_TMP/before"
  inode="$(ls -i "$SETTINGS" | awk '{print $1}')"
  run_script
  [ "$status" -eq 0 ] || false
  cmp "$TEST_TMP/before" "$SETTINGS"
  [ "$(ls -i "$SETTINGS" | awk '{print $1}')" = "$inode" ] || false
  rm "$SETTINGS"
  : > "$LIST"
  run_script
  [ "$status" -eq 0 ] || false
  [ ! -e "$SETTINGS" ] || false
}

@test "settings this script cannot rewrite faithfully are refused" {
  # Fails if a value that does not survive a round trip (a float too large or too small to hold,
  # one that rounds, a key given twice) is rewritten into something else.
  for json in '{"x": 1e400}' '{"x": 1, "x": 2}' '{"x": NaN}' '{"x": 1e-400}' \
    '{"x": 9007199254740993.0}' '{"x": 1e-9999999999999999999999}'; do
    printf '%s\n' "$json" > "$SETTINGS"
    cp "$SETTINGS" "$TEST_TMP/before"
    run_script
    [ "$status" -eq 1 ] || { echo "accepted: $json"; false; }
    [[ "$output" == *"is not valid JSON this script can rewrite"* ]] || false
    [[ "$output" != *"Traceback"* ]] || false
    cmp "$TEST_TMP/before" "$SETTINGS"
  done
}

@test "list lines with .. segments or control characters are not blocked" {
  # Fails if .. is collapsed (it can name another folder through a link), a NUL ends the run with
  # a traceback, or a Unicode line separator splits one line in two.
  printf '%s\n' "$DRIVE/Private A/../Private B" > "$LIST"
  printf '%s\000x\n' "$DRIVE/Nul" >> "$LIST"
  printf '%s\n%s\n%s\n' "$DRIVE/Sep$(printf '\342\200\250')x" "$DRIVE/Private A" \
    "$DRIVE/C1$(printf '\302\205')x" >> "$LIST"
  [ "$(tr -cd '\000' < "$LIST" | wc -c | tr -d ' ')" -eq 1 ] || false
  run_script
  [ "$status" -eq 0 ] || false
  [[ "$output" == *"warning: list line 1 not blocked: its path holds a .. segment"* ]] || false
  [[ "$output" == *"warning: list line 2 not blocked: its path holds a control character"* ]] || false
  [[ "$output" == *"warning: list line 3 not blocked: its path holds a control character"* ]] || false
  [[ "$output" == *"added: 2 rules (list line 4)"* ]] || false
  [[ "$output" == *"warning: list line 5 not blocked: its path holds a control character"* ]] || false
  [[ "$output" != *"Traceback"* ]] || false
}

@test "a record that is not a regular file is refused without hanging" {
  # Fails if a FIFO at the record path blocks the run, or deep JSON ends it with a traceback.
  echo '{}' > "$SETTINGS"
  mkfifo "$STATE"
  run python3 -c 'import subprocess,sys; sys.exit(subprocess.run(["bash", sys.argv[1]], timeout=10).returncode)' "$SCRIPT"
  [ "$status" -eq 1 ] || false
  [[ "$output" == *"error: the record is not a regular file; nothing changed"* ]] || false
  rm "$STATE"
  python3 -c 'import sys; open(sys.argv[1], "w").write("[" * 100000)' "$SETTINGS"
  run_script
  [ "$status" -eq 1 ] || false
  [[ "$output" != *"Traceback"* ]] || false
}

@test "a record write that fails after the settings landed says so" {
  # Fails if a failure after the settings rename reports that nothing changed.
  echo '{}' > "$SETTINGS"
  printf 'import os\nos.makedirs("%s/x", exist_ok=True)\n' "$STATE" > "$TEST_TMP/block.py"
  rm -f "$STATE"
  run_hooked after-settings=run:"$TEST_TMP/block.py"
  [ "$status" -eq 1 ] || false
  [[ "$output" == *"error: the settings file was updated, but the record could not be written; rerun so the leftover count is right"* ]] || false
  has_rule "Read(/$DRIVE/Private A/**)"
}

@test "a file error names no path" {
  # Fails if an OSError message prints a path, here a folder under a marked private folder.
  dir="$DRIVE/Config $MARK"; mkdir -p "$dir"
  echo '{}' > "$dir/settings.json"
  chmod 555 "$dir"
  run bash "$SCRIPT" --settings "$dir/settings.json"
  chmod 755 "$dir"
  [ "$status" -eq 1 ] || false
  [[ "$output" != *"$MARK"* ]] || false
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

# --- pass-2 phase review --------------------------------------------------------------------------

@test "the sweep never deletes a live input whose name matches the temp pattern" {
  # Fails if a settings file or list named like a temp file is swept before it is read.
  name=".blocked-folders.tmp-abcd1234.partial"
  echo '{"model": "keep"}' > "$HOME/.claude/$name"
  run bash "$SCRIPT" --settings "$HOME/.claude/$name"
  [ "$status" -eq 0 ] || false
  grep -q '"model": "keep"' "$HOME/.claude/$name"
}

@test "two settings files in one folder share the lock" {
  # Fails if a run for another settings file in the folder takes its own lock, so its sweep can
  # delete this run's staged file.
  echo '{}' > "$SETTINGS"
  echo '{}' > "$HOME/.claude/other.json"
  local here; here="$(cd "$(dirname "$BATS_TEST_FILENAME")" && pwd)"
  python3 -I "$here/hook.py" "$(dirname "$here")/blocked_folders.py" \
    before-compare=wait:"$TEST_TMP/go" -- "$LIST" "$SETTINGS" > "$TEST_TMP/run1.out" 2>&1 &
  first=$!
  for _ in $(seq 100); do [ "$(calls before-compare)" -ge 1 ] && break; sleep 0.05; done
  python3 -I "$here/hook.py" "$(dirname "$here")/blocked_folders.py" \
    -- "$LIST" "$HOME/.claude/other.json" > "$TEST_TMP/run2.out" 2>&1 &
  second=$!
  for _ in $(seq 200); do [ "$(calls lock-busy)" -ge 1 ] && break; sleep 0.05; done
  [ "$(calls lock-busy)" -eq 1 ] || { echo "the other file's run did not wait"; false; }
  [ "$(calls after-lock)" -eq 1 ] || false
  touch "$TEST_TMP/go"
  wait "$first" || false
  wait "$second" || false
  has_rule "Read(/$DRIVE/Private A/**)"
}

@test "a FIFO at the lock is refused without hanging" {
  # Fails if a FIFO at the lock path blocks the run.
  echo '{}' > "$SETTINGS"
  mkfifo "$HOME/.claude/blocked-folders.lock"
  run python3 -c 'import subprocess,sys; sys.exit(subprocess.run(["bash", sys.argv[1]], timeout=10).returncode)' "$SCRIPT"
  [ "$status" -eq 1 ] || false
  [[ "$output" == *"is not a regular file"* ]] || false
}

@test "a list that is not a regular file is exit 1, and names no path" {
  # Fails if a directory at the list path reads as a missing list (exit 2), or a message prints
  # the list's path.
  mkdir -p "$DRIVE/Cfg $MARK/list"
  run bash "$SCRIPT" --list "$DRIVE/Cfg $MARK/list"
  [ "$status" -eq 1 ] || false
  [[ "$output" == *"error: the list is not a regular file; nothing changed"* ]] || false
  [[ "$output" != *"$MARK"* ]] || false
  run bash "$SCRIPT" --list "$DRIVE/Cfg $MARK/none"
  [ "$status" -eq 2 ] || false
  [[ "$output" != *"$MARK"* ]] || false
}

@test "Settings.json in another case shares settings.json's record" {
  # Fails if a case variant of the default name, the same file on macOS, gets its own record.
  echo '{}' > "$SETTINGS"
  printf '%s\n' "$DRIVE/Private A" > "$LIST"
  bash "$SCRIPT" --settings "$HOME/.claude/Settings.json" >/dev/null
  [ -e "$STATE" ] || false
  [ ! -e "$HOME/.claude/blocked-folders.Settings.json.rules" ] || false
}

@test "the settings file keeps its group" {
  # Fails if the replacement takes the folder's group instead of the file's own, which changes who
  # its group bits admit.
  other="$(id -G | tr ' ' '\n' | grep -vx "$(id -g)" | head -1)"
  [ -n "$other" ] || skip "this user belongs to only one group"
  echo '{}' > "$SETTINGS"
  chgrp "$other" "$SETTINGS"
  run_script
  [ "$status" -eq 0 ] || false
  [ "$(python3 -c 'import os,sys; print(os.stat(sys.argv[1]).st_gid)' "$SETTINGS")" = "$other" ] || false
}

# --- pass-3 phase review: add-only, staging, reads ----------------------------------------------

@test "no run removes a rule, even after an interruption" {
  # Fails if a run, a stopped run, or the run after it deletes any deny rule.
  echo '{"permissions": {"deny": ["Bash(dd:*)"]}}' > "$SETTINGS"
  printf '%s\n' "$DRIVE/Private A" > "$LIST"
  bash "$SCRIPT" >/dev/null
  printf '%s\n' "$DRIVE/Private B" > "$LIST"
  run_hooked after-settings=stop
  [ "$status" -eq 9 ] || false
  : > "$LIST"
  run_script
  [ "$status" -eq 0 ] || false
  for r in 'Bash(dd:*)' "Read(/$DRIVE/Private A/**)" "Read(/$DRIVE/Private B/**)"; do has_rule "$r"; done
}

@test "a run stopped after staging leaves no copy of the settings behind" {
  # Fails if a staged copy of the settings outlives a stopped run.
  echo '{}' > "$SETTINGS"
  run_hooked before-compare=stop
  [ "$status" -eq 9 ] || false
  [ -n "$(ls -A "$HOME/.claude/.blocked-folders.staging" 2>/dev/null || true)" ] || false
  run_script
  [ "$status" -eq 0 ] || false
  [ -z "$(ls -A "$HOME/.claude/.blocked-folders.staging" 2>/dev/null || true)" ] || false
}

@test "a second settings file named like a temp file survives a run against settings.json" {
  # Fails if the sweep decides by name, so a run against one settings file deletes another file in
  # the folder that merely looks like a temp file.
  name=".blocked-folders.tmp-abcd1234.partial"
  echo '{"model": "keep"}' > "$HOME/.claude/$name"
  bash "$SCRIPT" --settings "$HOME/.claude/$name" >/dev/null
  echo '{}' > "$SETTINGS"
  run_script
  [ "$status" -eq 0 ] || false
  grep -q '"model": "keep"' "$HOME/.claude/$name"
}

@test "an edit made in place while the compare reads the file survives" {
  # Fails if the final compare trusts a read during which the same file changed in place.
  echo '{}' > "$SETTINGS"
  cat > "$TEST_TMP/edit.py" <<PY
if call == 1:
    with open("$SETTINGS", "r+") as f:
        f.seek(0)
        f.write('{"permissions": {"deny": ["Bash(hand-edit:*)"]}}\n')
        f.truncate()
PY
  run_hooked during-compare-read=run:"$TEST_TMP/edit.py"
  [ "$status" -eq 0 ] || false
  has_rule 'Bash(hand-edit:*)'
  has_rule "Read(/$DRIVE/Private A/**)"
}

@test "a settings link pointed at another profile while waiting writes the new profile" {
  # Fails if the link is resolved once, before the lock, so the run writes the old profile.
  mkdir -p "$TEST_TMP/p1" "$TEST_TMP/p2"
  echo '{}' > "$TEST_TMP/p1/settings.json"; echo '{}' > "$TEST_TMP/p2/settings.json"
  ln -s "$TEST_TMP/p1/settings.json" "$SETTINGS"
  printf 'import os\nos.unlink("%s")\nos.symlink("%s", "%s")\n' "$SETTINGS" "$TEST_TMP/p2/settings.json" "$SETTINGS" > "$TEST_TMP/switch.py"
  run_hooked after-lock=run:"$TEST_TMP/switch.py"
  [ "$status" -eq 0 ] || false
  grep -qF "Read(/$DRIVE/Private A/**)" "$TEST_TMP/p2/settings.json"
}

@test "a path ending in a carriage return is not trimmed into its sibling" {
  # Fails if every trailing CR is stripped, so a folder whose name ends in CR is blocked as the
  # folder without it.
  printf '%s\r\r\n%s\n' "$DRIVE/Private A" "$DRIVE/Private B" > "$LIST"
  run_script
  [ "$status" -eq 0 ] || false
  [[ "$output" == *"warning: list line 1 not blocked: its path holds a control character"* ]] || false
  [ -z "$(deny_rules | grep -F 'Private A' || true)" ] || false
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
