#!/usr/bin/env bats
#
# The standards installer writes the file loaded into every session, and its
# prose predecessor corrupted that file once. USER-CONTENT is the canary: text
# kept outside the managed block. If it disappears, the installer took more than
# its own block.

setup() {
  # A real path from the caller's shell must never reach a fixture (KI-01).
  unset CODE_ROOT CODEX_SKILLS_DIR CLAUDE_CONFIG_DIR
  export TEST_TMP="$(mktemp -d)"
  export HOME="$TEST_TMP/home"
  export TARGET="$HOME/.claude/CLAUDE.md"
  mkdir -p "$HOME/.claude"
  local here; here="$(cd "$(dirname "$BATS_TEST_FILENAME")" && pwd)"
  export SCRIPT="$(dirname "$here")/install-standards.sh"
  export STANDARDS="$(dirname "$here")/standards"
  export CORE="$TEST_TMP/core.md" TOOL="$TEST_TMP/tool.md"
  printf '# Global standards\n\n## Shell commands\n\n- Always double-quote paths.\n' > "$CORE"
  printf '## Claude Code\n\n- Prefer Grep.\n' > "$TOOL"
  OPEN='<!-- >>> global standards (managed by dev-setup) >>> -->'
  CLOSE='<!-- <<< global standards <<< -->'
  OLD_OPEN='<!-- >>> localclaude standards v0 >>> -->'
  OLD_CLOSE='<!-- <<< localclaude standards <<< -->'
}

teardown() { cd /; [ -n "${TEST_TMP:-}" ] && chmod -R u+w "$TEST_TMP" 2>/dev/null; rm -rf "$TEST_TMP"; }

# A mid-test `! grep` never fails a bats test; this does.
absent() { if grep -q -- "$1" "$2"; then echo "unexpected '$1' in $2" >&2; return 1; fi; }
canary_survives() { grep -q 'USER-CONTENT' "$TARGET"; }
markers_balanced() {
  [ "$(grep -cxF "$OPEN" "$TARGET")" -eq 1 ] &&
  [ "$(grep -cxF "$CLOSE" "$TARGET")" -eq 1 ] &&
  [ "$(grep -c 'localclaude standards' "$TARGET")" -eq 0 ]
}
new_block() { printf '%s\n%s\n%s\n' "$OPEN" "$1" "$CLOSE"; }

@test "missing file: creates one block holding core then tool" {
  run bash "$SCRIPT" "$CORE" "$TOOL" "$TARGET"
  [ "$status" -eq 0 ]
  markers_balanced
  [ "$(grep -n 'Always double-quote paths' "$TARGET" | cut -d: -f1)" -lt "$(grep -n '^## Claude Code' "$TARGET" | cut -d: -f1)" ]
}

@test "new markers present: replaces the block and keeps content on both sides" {
  { echo "USER-CONTENT above"; echo; new_block "stale body"; echo; echo "USER-CONTENT below"; } > "$TARGET"
  run bash "$SCRIPT" "$CORE" "$TOOL" "$TARGET"
  [ "$status" -eq 0 ]
  markers_balanced
  grep -q 'USER-CONTENT above' "$TARGET"
  grep -q 'USER-CONTENT below' "$TARGET"
  absent 'stale body' "$TARGET"
}

@test "old localclaude block: replaced once, no second block, user content kept" {
  { echo "USER-CONTENT above"; echo "$OLD_OPEN"; echo "stale body"; echo "$OLD_CLOSE"; echo "USER-CONTENT below"; } > "$TARGET"
  run bash "$SCRIPT" "$CORE" "$TOOL" "$TARGET"
  [ "$status" -eq 0 ]
  markers_balanced
  grep -q 'USER-CONTENT above' "$TARGET"
  grep -q 'USER-CONTENT below' "$TARGET"
  absent 'stale body' "$TARGET"
}

@test "old and new markers together: refuses and changes nothing" {
  { echo "$OLD_OPEN"; echo "old"; echo "$OLD_CLOSE"; new_block "new"; echo "USER-CONTENT"; } > "$TARGET"
  cp "$TARGET" "$TEST_TMP/before"
  run bash "$SCRIPT" "$CORE" "$TOOL" "$TARGET"
  [ "$status" -eq 1 ]
  [[ "$output" == *"OLD AND NEW MARKERS"* ]] || false
  cmp "$TARGET" "$TEST_TMP/before"
}

@test "old block missing its closing marker: refuses, not treated as unmarked" {
  { echo "$OLD_OPEN"; echo "stale"; echo "USER-CONTENT"; } > "$TARGET"
  cp "$TARGET" "$TEST_TMP/before"
  run bash "$SCRIPT" --adopt "$CORE" "$TOOL" "$TARGET"
  [ "$status" -eq 1 ]
  [[ "$output" == *"MARKER MISMATCH"* ]] || false
  cmp "$TARGET" "$TEST_TMP/before"
}

@test "an old .localclaude.bak is neither modified nor reused" {
  { echo "USER-CONTENT"; new_block "stale"; } > "$TARGET"
  echo KEEP > "$TARGET.localclaude.bak"
  run bash "$SCRIPT" "$CORE" "$TOOL" "$TARGET"
  [ "$status" -eq 0 ]
  [ "$(cat "$TARGET.localclaude.bak")" = KEEP ]
  grep -q 'stale' "$TARGET.standards.bak"
}

@test "a tool file without a final newline still gets a whole-line closing marker" {
  printf '## Claude Code\n\n- Prefer Grep.' > "$TOOL"
  run bash "$SCRIPT" "$CORE" "$TOOL" "$TARGET"
  [ "$status" -eq 0 ]
  markers_balanced
  grep -qx -- '- Prefer Grep.' "$TARGET"
}

@test "a standards file holding a marker line is refused before any write" {
  { cat "$CORE"; echo "$CLOSE"; } > "$TEST_TMP/bad.md"
  run bash "$SCRIPT" "$TEST_TMP/bad.md" "$TOOL" "$TARGET"
  [ "$status" -eq 1 ]
  [[ "$output" == *"CONTAINS A MARKER LINE"* ]] || false
  [ ! -e "$TARGET" ]
}

@test "a missing standards file is refused before any write" {
  run bash "$SCRIPT" "$TEST_TMP/nope.md" "$TOOL" "$TARGET"
  [ "$status" -eq 1 ]
  [ ! -e "$TARGET" ]
}

@test "the real standards files install with both headings, core first" {
  run bash "$SCRIPT" "$STANDARDS/core.md" "$STANDARDS/claude.md" "$TARGET"
  [ "$status" -eq 0 ]
  markers_balanced
  [ "$(grep -n '^# Global standards' "$TARGET" | cut -d: -f1)" -lt "$(grep -n '^## Claude Code' "$TARGET" | cut -d: -f1)" ]
}

@test "no markers: --adopt appends without disturbing existing content" {
  printf 'USER-CONTENT only\n' > "$TARGET"
  run bash "$SCRIPT" --adopt "$CORE" "$TOOL" "$TARGET"
  [ "$status" -eq 0 ]
  canary_survives
  markers_balanced
}

@test "closing marker deleted by hand: refuses and changes nothing" {
  { echo "$OPEN"; echo "stale body"; echo "USER-CONTENT below the missing close"; } > "$TARGET"
  cp "$TARGET" "$TEST_TMP/before"
  run bash "$SCRIPT" "$CORE" "$TOOL" "$TARGET"
  [ "$status" -eq 1 ]
  [[ "$output" == *"MARKER MISMATCH"* ]] || false
  cmp "$TARGET" "$TEST_TMP/before"
}

@test "opening marker deleted by hand: refuses and changes nothing" {
  { echo "USER-CONTENT above"; echo "stale body"; echo "$CLOSE"; } > "$TARGET"
  cp "$TARGET" "$TEST_TMP/before"
  run bash "$SCRIPT" "$CORE" "$TOOL" "$TARGET"
  [ "$status" -eq 1 ]
  cmp "$TARGET" "$TEST_TMP/before"
}

@test "prose quoting a marker prefix is not mistaken for a delimiter" {
  { echo "USER-CONTENT above"
    echo "See the \`<!-- >>> global standards\` marker for details."
    new_block "stale body"
    echo "USER-CONTENT below"; } > "$TARGET"
  run bash "$SCRIPT" "$CORE" "$TOOL" "$TARGET"
  [ "$status" -eq 0 ]
  markers_balanced
  canary_survives
  grep -q 'See the' "$TARGET"
  absent 'stale body' "$TARGET"
}

@test "a backup is written before any modification" {
  { echo "USER-CONTENT"; new_block "stale"; } > "$TARGET"
  run bash "$SCRIPT" "$CORE" "$TOOL" "$TARGET"
  [ "$status" -eq 0 ]
  grep -q 'stale' "$TARGET.standards.bak"
}

@test "re-running is idempotent and says so" {
  run bash "$SCRIPT" "$CORE" "$TOOL" "$TARGET"; [ "$status" -eq 0 ]
  cp "$TARGET" "$TEST_TMP/first"
  run bash "$SCRIPT" "$CORE" "$TOOL" "$TARGET"; [ "$status" -eq 0 ]
  cmp "$TARGET" "$TEST_TMP/first" || false
  [ "$output" = "already current" ]
}

@test "a symlinked target is refused, not written through" {
  printf 'SECRET-CANARY\n' > "$TEST_TMP/real.md"
  ln -s "$TEST_TMP/real.md" "$TARGET"
  run bash "$SCRIPT" "$CORE" "$TOOL" "$TARGET"
  [ "$status" -eq 1 ]
  grep -q 'SECRET-CANARY' "$TEST_TMP/real.md"
  absent 'global standards' "$TEST_TMP/real.md"
}

@test "a dangling symlink target is refused, not written through" {
  printf 'USER-CONTENT outside the config dir\n' > "$TEST_TMP/outside.md"
  ln -s "$TEST_TMP/absent.md" "$TARGET"
  run bash "$SCRIPT" "$CORE" "$TOOL" "$TARGET"
  [ "$status" -eq 1 ]
  [[ "$output" == *"SYMLINK"* ]] || false
  [ ! -e "$TEST_TMP/absent.md" ]
}

@test "two managed blocks: refuses and changes nothing" {
  { new_block "USER-CONTENT first block"; new_block "second block"; } > "$TARGET"
  cp "$TARGET" "$TEST_TMP/before"
  run bash "$SCRIPT" "$CORE" "$TOOL" "$TARGET"
  [ "$status" -eq 1 ]
  [[ "$output" == *"TWO MANAGED BLOCKS"* ]] || false
  cmp "$TARGET" "$TEST_TMP/before"
}

@test "a line starting with the marker text is not treated as a marker" {
  { echo "# My notes"; echo
    echo "$OPEN this line is prose, not a marker"
    echo "USER-CONTENT must survive"
    echo "$CLOSE"; echo; echo "More USER-CONTENT below."; } > "$TARGET"
  run bash "$SCRIPT" "$CORE" "$TOOL" "$TARGET"
  [ "$status" -eq 1 ]
  grep -q 'USER-CONTENT must survive' "$TARGET"
  grep -q 'More USER-CONTENT below' "$TARGET"
}

@test "complete block: prefix prose before and inside does not delimit replacement" {
  { echo '<!-- >>> global standards quoted prose'
    echo "$OPEN"
    echo '<!-- <<< global standards quoted prose'
    echo 'STALE'
    echo "$CLOSE"
    echo 'USER-CONTENT'; } > "$TARGET"
  run bash "$SCRIPT" "$CORE" "$TOOL" "$TARGET"
  [ "$status" -eq 0 ]
  grep -q 'quoted prose' "$TARGET"
  absent 'STALE' "$TARGET"
  canary_survives
}

@test "unmarked file without --adopt: refuses, target and backup untouched" {
  printf '# My rules\n\n## Command conventions\n\nStale instructions\n' > "$TARGET"
  cp "$TARGET" "$TEST_TMP/before"
  run bash "$SCRIPT" "$CORE" "$TOOL" "$TARGET"
  [ "$status" -eq 1 ]
  [[ "$output" == *"--adopt"* ]] || false
  cmp "$TARGET" "$TEST_TMP/before"
  [ ! -e "$TARGET.standards.bak" ]
}

@test "--adopt preserves personal headings shared with the standards" {
  printf '## Shell commands\n\nUSER-CONTENT\n' > "$TARGET"
  run bash "$SCRIPT" --adopt "$CORE" "$TOOL" "$TARGET"
  [ "$status" -eq 0 ]
  canary_survives
  markers_balanced
}

@test "unreadable adopted input refuses without appending standards" {
  printf 'USER-CONTENT\n' > "$TARGET"
  cp "$TARGET" "$TEST_TMP/before"
  mkdir "$TEST_TMP/bin"
  printf '#!/bin/sh\nexit 127\n' > "$TEST_TMP/bin/python3"
  chmod +x "$TEST_TMP/bin/python3"
  PATH="$TEST_TMP/bin:$PATH" run bash "$SCRIPT" --adopt "$CORE" "$TOOL" "$TARGET"
  [ "$status" -eq 1 ]
  cmp "$TARGET" "$TEST_TMP/before"
}

@test "a backup symlink cannot overwrite unrelated content" {
  echo USER-CONTENT > "$TARGET"
  echo KEEP > "$TEST_TMP/canary"
  ln -s "$TEST_TMP/canary" "$TARGET.standards.bak"
  run bash "$SCRIPT" --adopt "$CORE" "$TOOL" "$TARGET"
  [ "$status" -eq 1 ]
  [ "$(cat "$TEST_TMP/canary")" = KEEP ]
  [ "$(cat "$TARGET")" = USER-CONTENT ]
}

@test "a hardlinked backup cannot overwrite unrelated content" {
  echo USER-CONTENT > "$TARGET"
  echo KEEP > "$TEST_TMP/canary"
  ln "$TEST_TMP/canary" "$TARGET.standards.bak"
  run bash "$SCRIPT" --adopt "$CORE" "$TOOL" "$TARGET"
  [ "$status" -eq 0 ]
  [ "$(cat "$TEST_TMP/canary")" = KEEP ]
  [ "$(cat "$TARGET.standards.bak")" = USER-CONTENT ]
}

@test "a failed prefix read refuses without losing personal content" {
  { echo USER-CONTENT; new_block "stale"; echo SUFFIX; } > "$TARGET"
  cp "$TARGET" "$TEST_TMP/before"
  mkdir "$TEST_TMP/bin"
  printf '#!/bin/bash\nif [ "$#" -eq 3 ]; then exit 1; fi\nexec /usr/bin/head "$@"\n' > "$TEST_TMP/bin/head"
  chmod +x "$TEST_TMP/bin/head"
  run env PATH="$TEST_TMP/bin:$PATH" bash "$SCRIPT" "$CORE" "$TOOL" "$TARGET"
  [ "$status" -eq 1 ]
  cmp "$TARGET" "$TEST_TMP/before"
  # red if the refusal is silent: the user then sees no reason it stopped
  [[ "$output" == *"ASSEMBLE FAILED"* ]] || false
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

# --- the change report ----------------------------------------------------------

# installed: the target holding USER-CONTENT and the current standards block.
installed() {
  { echo "USER-CONTENT"; echo; } > "$TARGET"
  bash "$SCRIPT" --adopt "$CORE" "$TOOL" "$TARGET" >/dev/null
}

@test "an unchanged block prints already current and writes nothing" {
  # Fails if a rerun with nothing to change replaces the file or writes a backup.
  installed
  rm -f "$TARGET.standards.bak"
  local inode; inode="$(ls -i "$TARGET" | cut -d" " -f1)"
  cp "$TARGET" "$TEST_TMP/before"
  run bash "$SCRIPT" "$CORE" "$TOOL" "$TARGET"
  [ "$status" -eq 0 ] || false
  [ "$output" = "already current" ] || false
  [ "$(ls -i "$TARGET" | cut -d" " -f1)" = "$inode" ] || false
  cmp "$TARGET" "$TEST_TMP/before" || false
  [ ! -e "$TARGET.standards.bak" ]
}

@test "an unchanged block leaves an existing backup untouched" {
  # Fails if the backup is rewritten when nothing changed.
  installed
  printf 'OLD-BACKUP\n' > "$TARGET.standards.bak"
  run bash "$SCRIPT" "$CORE" "$TOOL" "$TARGET"
  [ "$output" = "already current" ] || false
  grep -qx 'OLD-BACKUP' "$TARGET.standards.bak"
}

@test "a changed block prints updated with the lines added and removed" {
  # Fails if a real change is reported without its size, or the markers are counted.
  installed
  printf '# Global standards\n\n## Shell commands\n\n- Always quote paths.\n- New one.\n- Another.\n' > "$CORE"
  run bash "$SCRIPT" "$CORE" "$TOOL" "$TARGET"
  [ "$status" -eq 0 ] || false
  [ "$output" = "updated (+3 -1 lines)" ]
}

@test "an old-marker block with an unchanged body prints updated with no line changes" {
  # Fails if the one-time marker migration is called already current, or its markers counted.
  { echo "USER-CONTENT"; printf '%s\n' "$OLD_OPEN"; cat "$CORE"; echo; cat "$TOOL"; printf '%s\n' "$OLD_CLOSE"; } > "$TARGET"
  run bash "$SCRIPT" "$CORE" "$TOOL" "$TARGET"
  [ "$status" -eq 0 ] || false
  [ "$output" = "updated (+0 -0 lines)" ]
}

@test "--adopt on an unmarked file prints adopted" {
  # Fails if adopting a file is reported as a plain update.
  echo "USER-CONTENT" > "$TARGET"
  run bash "$SCRIPT" --adopt "$CORE" "$TOOL" "$TARGET"
  [ "$status" -eq 0 ] || false
  [ "$output" = "adopted" ]
}

@test "--adopt on a file that already has the block reports it as current" {
  # Fails if --adopt calls every run an adoption.
  installed
  run bash "$SCRIPT" --adopt "$CORE" "$TOOL" "$TARGET"
  [ "$status" -eq 0 ] || false
  [ "$output" = "already current" ]
}

@test "a missing file prints created" {
  # Control: a first install says so.
  run bash "$SCRIPT" "$CORE" "$TOOL" "$TARGET"
  [ "$status" -eq 0 ] || false
  [ "$output" = "created" ]
}

@test "a comparison that fails refuses before any backup" {
  # Fails if a failed compare (cmp exit 2) is taken for a change, and the target backed up and replaced.
  installed
  rm -f "$TARGET.standards.bak"
  printf 'changed\n' >> "$CORE"
  mkdir -p "$TEST_TMP/bin" && printf '#!/bin/sh\nexit 2\n' > "$TEST_TMP/bin/cmp" && chmod +x "$TEST_TMP/bin/cmp"
  cp "$TARGET" "$TEST_TMP/before"
  PATH="$TEST_TMP/bin:$PATH" run bash "$SCRIPT" "$CORE" "$TOOL" "$TARGET"
  [ "$status" -eq 1 ] || false
  [[ "$output" == *"CANNOT COMPARE"* ]] || false
  [ ! -e "$TARGET.standards.bak" ] || false
  cmp "$TARGET" "$TEST_TMP/before"
}

@test "an empty managed block counts no marker as a removed line" {
  # Fails if the block range runs past an empty block and counts its closing marker.
  { echo "USER-CONTENT"; printf '%s\n%s\n' "$OPEN" "$CLOSE"; } > "$TARGET"
  run bash "$SCRIPT" "$CORE" "$TOOL" "$TARGET"
  [ "$status" -eq 0 ] || false
  [[ "$output" == "updated (+"*" -0 lines)" ]]
}

@test "a target edited while the install runs is refused, and the edit kept" {
  # Fails if a user edit made after the read is backed up and then replaced (pass 1, Codex 17).
  installed
  printf 'changed\n' >> "$CORE"
  mkdir -p "$TEST_TMP/bin"
  printf '#!/bin/sh\nprintf "EDITED-MEANWHILE\\n" >> "%s"\nexec /usr/bin/diff "$@"\n' "$TARGET" > "$TEST_TMP/bin/diff"
  chmod +x "$TEST_TMP/bin/diff"
  PATH="$TEST_TMP/bin:$PATH" run bash "$SCRIPT" "$CORE" "$TOOL" "$TARGET"
  [ "$status" -eq 1 ] || false
  [[ "$output" == *"CHANGED WHILE"* ]] || false
  grep -q 'EDITED-MEANWHILE' "$TARGET"
}

# --- external review pass 2 fixes ----------------------------------------------

@test "already current means the live target matches, not only the snapshot" {
  # Fails if an edit made after the snapshot is reported as already current (pass 2, Codex 3).
  installed
  mkdir -p "$TEST_TMP/bin"
  printf '#!/bin/sh\nprintf "EDITED-MEANWHILE\\n" >> "%s"\nexec /usr/bin/diff "$@"\n' "$TARGET" > "$TEST_TMP/bin/diff"
  chmod +x "$TEST_TMP/bin/diff"
  PATH="$TEST_TMP/bin:$PATH" run bash "$SCRIPT" "$CORE" "$TOOL" "$TARGET"
  [ "$status" -eq 1 ] || false
  [[ "$output" == *"CHANGED WHILE"* ]]
}

@test "an update keeps the target's file mode" {
  # Fails if the candidate's 0600 replaces a 0644 target (Gemini c4 4).
  installed
  chmod 644 "$TARGET"
  printf 'changed\n' >> "$CORE"
  run bash "$SCRIPT" "$CORE" "$TOOL" "$TARGET"
  [ "$status" -eq 0 ] || false
  [ "$(python3 -c 'import os,sys; print(oct(os.stat(sys.argv[1]).st_mode & 0o777))' "$TARGET")" = 0o644 ]
}

@test "a new target follows the caller's umask" {
  # Fails if the created file gets a fixed 0644 that a restrictive umask forbids (pass 3, Codex 6).
  umask 077
  run bash "$SCRIPT" "$CORE" "$TOOL" "$TARGET"
  [ "$status" -eq 0 ] || false
  [ "$(python3 -c 'import os,sys; print(oct(os.stat(sys.argv[1]).st_mode & 0o777))' "$TARGET")" = 0o600 ]
}

@test "a new target is created under a umask that removes owner write" {
  # Fails if the staged copy is created first and then reopened for writing, which a umask
  # without owner write refuses (pass 4, Codex 7).
  umask 0222
  run bash "$SCRIPT" "$CORE" "$TOOL" "$TARGET"
  [ "$status" -eq 0 ] || false
  [[ "$output" == *created* ]] || false
  [ "$(python3 -c 'import os,sys; print(oct(os.stat(sys.argv[1]).st_mode & 0o777))' "$TARGET")" = 0o444 ]
}

@test "a missing target folder is created under the caller's umask" {
  # Fails if the folder is made under the script's private umask, so a 022 caller gets 0700
  # (pass 5, Codex 13, Gemini 7).
  umask 022
  run bash "$SCRIPT" "$CORE" "$TOOL" "$TEST_TMP/new/dir/CLAUDE.md"
  [ "$status" -eq 0 ] || false
  [ "$(python3 -c 'import os,sys; print(oct(os.stat(sys.argv[1]).st_mode & 0o777))' "$TEST_TMP/new/dir")" = 0o755 ]
}

@test "the installer's Python never imports from the working directory" {
  # Fails if a module in the caller's folder shadows the standard library the helper imports
  # (pass 5, Codex 2).
  mkdir -p "$TEST_TMP/cwd"
  printf 'open("%s/HIJACKED", "w").close()\nfrom random import *\n' "$TEST_TMP" > "$TEST_TMP/cwd/secrets.py"
  cp "$TEST_TMP/cwd/secrets.py" "$TEST_TMP/cwd/stat.py"
  (cd "$TEST_TMP/cwd" && umask 022 && bash "$SCRIPT" "$CORE" "$TOOL" "$TARGET" && printf 'x\n' >> "$CORE" && bash "$SCRIPT" "$CORE" "$TOOL" "$TARGET")
  [ -f "$TARGET" ] || false
  [ ! -e "$TEST_TMP/HIJACKED" ]
}

@test "an update keeps the target's mode where stat is GNU's" {
  # Fails if BSD stat's -f is tried first: GNU stat reads it as --file-system, prints file-system
  # lines and fails, and chmod gets those lines with the mode (pass 3, Gemini 1, Codex 16).
  installed
  chmod 640 "$TARGET"
  printf 'changed\n' >> "$CORE"
  mkdir -p "$TEST_TMP/bin"
  printf '#!/bin/sh\ncase "$1" in -f) echo "  File: \\"$3\\""; echo "    ID: 0 Namelen: 255"; exit 1 ;; -c) exec python3 -c "import os, sys; print(oct(os.stat(sys.argv[1]).st_mode & 0o777)[2:])" "$3" ;; esac\nexit 1\n' > "$TEST_TMP/bin/stat"
  chmod +x "$TEST_TMP/bin/stat"
  PATH="$TEST_TMP/bin:$PATH" run bash "$SCRIPT" "$CORE" "$TOOL" "$TARGET"
  [ "$status" -eq 0 ] || false
  [ "$(python3 -c 'import os,sys; print(oct(os.stat(sys.argv[1]).st_mode & 0o777))' "$TARGET")" = 0o640 ]
}

@test "a new target is never left half written" {
  # Fails if the create path writes in place, so a failed write leaves a partial file (Codex 15).
  mkdir -p "$TEST_TMP/bin"
  # The publish step fails: nothing may be left at the target, and no staging file beside it.
  printf '#!/bin/sh\nexit 1\n' > "$TEST_TMP/bin/ln"
  chmod +x "$TEST_TMP/bin/ln"
  PATH="$TEST_TMP/bin:$PATH" run bash "$SCRIPT" "$CORE" "$TOOL" "$TARGET"
  [ "$status" -eq 1 ] || false
  [ ! -e "$TARGET" ] || false
  [ -z "$(ls -A "$(dirname "$TARGET")")" ]
}
