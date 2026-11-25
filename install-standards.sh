#!/usr/bin/env bash
# install-standards.sh — install the global standards into an agent's instructions file.
#
# Joins the shared standards with one tool's section and writes them as a marked
# block, so a rerun replaces the block rather than appending. The prose procedure
# this replaced corrupted ~/.claude/CLAUDE.md once: a truncated marker quoted in
# the prose was matched instead of the real delimiter.
#
# Usage:
#   install-standards.sh [--adopt] <core-file> <tool-file> [target]
#     target defaults to $HOME/.claude/CLAUDE.md
#
# Prints what it did: created, adopted, updated (+A -R lines), counting the
# block's lines and not its markers, or already current, when it writes nothing,
# not even the backup.
#
# Exit 0  block installed or already current
# Exit 1  refused — the target is in a state this script will not guess at
#
# It refuses rather than repairs when marker counts disagree. A file with one
# opening marker and no closing marker is ambiguous: the user may have deleted
# the closing line by hand, and every automatic reading of that loses content.

set -uo pipefail

OPEN_LINE='<!-- >>> global standards (managed by dev-setup) >>> -->'
CLOSE_LINE='<!-- <<< global standards <<< -->'
# Whole-line patterns. A prefix match let prose at column zero count as a marker
# and, paired with a real closing line, replace content that was not its own.
NEW_OPEN_RE='^<!-- >>> global standards.*>>> -->$'
NEW_CLOSE_RE='^<!-- <<< global standards <<< -->$'
# Blocks installed before dev-setup existed carry the old name; a rerun replaces one once.
OLD_OPEN_RE='^<!-- >>> localclaude standards.*>>> -->$'
OLD_CLOSE_RE='^<!-- <<< localclaude standards <<< -->$'
ANY_MARKER_RE="$NEW_OPEN_RE|$NEW_CLOSE_RE|$OLD_OPEN_RE|$OLD_CLOSE_RE"

USAGE='usage: install-standards.sh [--adopt] <core-file> <tool-file> [target]'
ADOPT=0
if [ "${1:-}" = --adopt ]; then ADOPT=1; shift; fi
CORE="${1:?$USAGE}"
TOOL="${2:?$USAGE}"
TARGET="${3:-$HOME/.claude/CLAUDE.md}"

# The script's own working files are private and writable whatever the caller's umask; a
# new target is created under the caller's umask, kept here.
CALLER_UMASK="$(umask)"
umask 077

CANON="" TMP="" BACKUP_TMP="" SNAP="" STAGE="" OLD_BODY="" NEW_BODY=""
cleanup() { local f; for f in "$CANON" "$TMP" "$BACKUP_TMP" "$SNAP" "$STAGE" "$OLD_BODY" "$NEW_BODY"; do [ -n "$f" ] && rm -f -- "$f"; done; return 0; }
trap cleanup EXIT

count() { grep -cE "$1" "$2" || true; }
# Exactly one new-style block and no old marker: the state every write must leave.
one_new_block() {
  [ "$(count "$NEW_OPEN_RE" "$1")" = 1 ] && [ "$(count "$NEW_CLOSE_RE" "$1")" = 1 ] &&
    [ "$(count "$OLD_OPEN_RE|$OLD_CLOSE_RE" "$1")" = 0 ]
}

for f in "$CORE" "$TOOL"; do
  [ -f "$f" ] || { echo "STANDARDS FILE NOT FOUND: $f"; exit 1; }
  # A marker line inside a source would split the installed block on the next run.
  [ "$(count "$ANY_MARKER_RE" "$f")" = 0 ] || { echo "STANDARDS FILE CONTAINS A MARKER LINE: $f"; exit 1; }
done
core_text="$(cat "$CORE")" || { echo "CANNOT READ $CORE"; exit 1; }
tool_text="$(cat "$TOOL")" || { echo "CANNOT READ $TOOL"; exit 1; }
CANON="$(mktemp "${TMPDIR:-/tmp}/standards.XXXXXX")" || { echo "MKTEMP FAILED"; exit 1; }
# $(cat) drops trailing newlines, so each part ends on exactly one: a source
# without a final newline cannot glue the closing marker onto its last line.
printf '%s\n' "$OPEN_LINE" "$core_text" "" "$tool_text" "$CLOSE_LINE" > "$CANON" \
  || { echo "CANNOT ASSEMBLE STANDARDS"; exit 1; }

(umask "$CALLER_UMASK" && mkdir -p "$(dirname "$TARGET")") || { echo "CANNOT CREATE TARGET DIRECTORY"; exit 1; }

# Test the link before testing existence: a dangling symlink satisfies `! -e`,
# so the create path would follow it and write outside the config directory.
[ -L "$TARGET" ] && { echo "TARGET IS A SYMLINK — refusing to write through it"; exit 1; }

if [ ! -e "$TARGET" ]; then
  # Staged beside the target and published with ln, which refuses an existing name: a
  # failed write leaves nothing, and a file that appeared meanwhile is never written over.
  # Created as any new file is, under the caller's umask, so the kernel applies it and any
  # default ACL; written through the descriptor that created it, which a umask without owner
  # write allows.
  # The name is printed first, so cleanup removes a copy whose write failed.
  STAGE="$(python3 -I -c '
import os, secrets, sys
data = open(sys.argv[1], "rb").read()
os.umask(int(sys.argv[3], 8))
while True:
    path = "%s.new.%s" % (sys.argv[2], secrets.token_hex(4))
    try:
        fd = os.open(path, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o666)
        break
    except FileExistsError:
        continue
print(path, flush=True)
with os.fdopen(fd, "wb") as out:
    out.write(data)
' "$CANON" "$TARGET" "$CALLER_UMASK")" \
    && ln "$STAGE" "$TARGET" || { echo "WRITE FAILED — or $TARGET appeared meanwhile; target unchanged"; exit 1; }
  RESULT="created"
else
  [ -f "$TARGET" ] || { echo "TARGET IS NOT A REGULAR FILE"; exit 1; }
  # Every read below is of this one snapshot, and the target must still match it at the end:
  # an edit made meanwhile is refused, never backed up and replaced.
  SNAP="$(mktemp "${TMPDIR:-/tmp}/target.XXXXXX")" && cat "$TARGET" > "$SNAP" \
    || { echo "CANNOT READ $TARGET — target unchanged"; exit 1; }

  n_new=$(( $(count "$NEW_OPEN_RE" "$SNAP") + $(count "$NEW_CLOSE_RE" "$SNAP") ))
  n_old=$(( $(count "$OLD_OPEN_RE" "$SNAP") + $(count "$OLD_CLOSE_RE" "$SNAP") ))
  if [ "$n_new" -gt 0 ] && [ "$n_old" -gt 0 ]; then
    echo "OLD AND NEW MARKERS in $TARGET — cannot tell which block is current."
    echo "Delete the stale one by hand; refusing to edit."
    exit 1
  fi
  if [ "$n_old" -gt 0 ]; then OPEN_RE="$OLD_OPEN_RE"; CLOSE_RE="$OLD_CLOSE_RE"
  else OPEN_RE="$NEW_OPEN_RE"; CLOSE_RE="$NEW_CLOSE_RE"; fi

  n_open="$(count "$OPEN_RE" "$SNAP")"
  n_close="$(count "$CLOSE_RE" "$SNAP")"
  if [ "$n_open" != "$n_close" ]; then
    echo "MARKER MISMATCH in $TARGET — $n_open opening, $n_close closing."
    echo "Repair the block by hand; refusing to edit."
    exit 1
  fi
  if [ "$n_open" -gt 1 ]; then
    # Two blocks means an earlier run appended where it should have replaced,
    # and picking one silently discards the other.
    echo "TWO MANAGED BLOCKS in $TARGET — cannot tell which is current."
    echo "Delete the stale one by hand; refusing to edit."
    exit 1
  fi

  TMP="$(mktemp "${TMPDIR:-/tmp}/instructions.XXXXXX")" || { echo "MKTEMP FAILED"; exit 1; }

  if [ "$n_open" = "0" ]; then
    # Unmarked bytes carry no ownership information, whatever their headings.
    [ "$ADOPT" = 1 ] || { echo "UNMARKED FILE — review and reconcile it, then use --adopt; target unchanged" >&2; exit 1; }
    python3 -I - "$SNAP" <<'PYCODE' || { echo "UNREADABLE TARGET — target unchanged" >&2; exit 1; }
import pathlib, sys
pathlib.Path(sys.argv[1]).read_text()
PYCODE
    { cat "$SNAP" && printf '\n' && cat "$CANON"; } > "$TMP" || { echo "ASSEMBLE FAILED"; exit 1; }
    RESULT="adopted"
  else
    # head/tail/cat, not awk -v: the block is multi-line, and awk -v truncates it.
    open_line="$(grep -nE "$OPEN_RE" "$SNAP" | cut -d: -f1)"
    close_line="$(awk -v s="$open_line" -v c="$CLOSE_RE" 'NR >= s && $0 ~ c { print NR; exit }' "$SNAP")"
    [ -n "$close_line" ] || { echo "NO CLOSING MARKER AFTER THE OPENING MARKER — refusing"; exit 1; }
    # Every read must succeed; a successful tail cannot excuse a failed prefix. Stdout is the
    # candidate file here, so the message goes to stderr.
    { if [ "$open_line" -gt 1 ]; then head -n "$((open_line - 1))" "$SNAP" || { echo "ASSEMBLE FAILED — cannot read the lines above the block" >&2; exit 1; }; fi
      cat "$CANON" && tail -n +"$((close_line + 1))" "$SNAP"; } > "$TMP" \
      || { echo "ASSEMBLE FAILED"; exit 1; }
    # Count the change over the block's lines only, so a marker rename counts as none.
    # awk, not a sed range: an empty block's range would run onto its closing marker. Each
    # side is produced and checked first, so a failed read is not counted as a change.
    OLD_BODY="$(mktemp "${TMPDIR:-/tmp}/old-block.XXXXXX")" && NEW_BODY="$(mktemp "${TMPDIR:-/tmp}/new-block.XXXXXX")" \
      && awk -v o="$open_line" -v c="$close_line" 'NR > o && NR < c' "$SNAP" > "$OLD_BODY" \
      && sed '1d;$d' "$CANON" > "$NEW_BODY" || { echo "CANNOT READ THE BLOCKS — target unchanged"; exit 1; }
    rc=0
    delta="$(diff "$OLD_BODY" "$NEW_BODY")" || rc=$?
    [ "$rc" -le 1 ] || { echo "CANNOT COMPARE THE BLOCKS — target unchanged"; exit 1; }
    added="$(printf '%s\n' "$delta" | grep -c '^>' || true)"; removed="$(printf '%s\n' "$delta" | grep -c '^<' || true)"
    RESULT="updated (+$added -$removed lines)"
  fi

  # Verify the candidate before it replaces anything.
  one_new_block "$TMP" || { echo "CANDIDATE REJECTED — marker counts are wrong; $TARGET untouched"; exit 1; }
  diff -q <(awk -v o="$NEW_OPEN_RE" -v c="$NEW_CLOSE_RE" '$0 ~ o{p=1} p{print} $0 ~ c&&p{exit}' "$TMP") "$CANON" >/dev/null \
    || { echo "CANDIDATE REJECTED — block differs from the standards; $TARGET untouched"; exit 1; }

  # The live target must still be the snapshot, on every path, "already current" included.
  rc=0; cmp -s "$SNAP" "$TARGET" || rc=$?
  case "$rc" in
    0) ;;
    1) echo "$TARGET CHANGED WHILE INSTALLING — refusing; target unchanged"; exit 1 ;;
    *) echo "CANNOT COMPARE WITH $TARGET — target unchanged"; exit 1 ;;
  esac

  # Nothing to change: write nothing, not even the backup.
  rc=0; cmp -s "$TMP" "$SNAP" || rc=$?
  case "$rc" in
    0) echo "already current"; exit 0 ;;
    1) ;;
    *) echo "CANNOT COMPARE WITH $TARGET — target unchanged"; exit 1 ;;
  esac

  BACKUP="$TARGET.standards.bak"
  [ ! -L "$BACKUP" ] && { [ ! -e "$BACKUP" ] || [ -f "$BACKUP" ]; } \
    || { echo "BACKUP IS NOT A REGULAR FILE — refusing"; exit 1; }
  # Replace the backup inode instead of writing through a possible hard link.
  BACKUP_TMP="$(mktemp "${TARGET}.backup.XXXXXX")" || { echo "MKTEMP FAILED"; exit 1; }
  cp -p "$TARGET" "$BACKUP_TMP" || { echo "BACKUP FAILED"; exit 1; }
  # Python, not stat: BSD and GNU stat read -f differently, and a failed probe can still print.
  python3 -I -c 'import os, stat, sys; os.chmod(sys.argv[2], stat.S_IMODE(os.stat(sys.argv[1]).st_mode))' \
    "$TARGET" "$TMP" || { echo "CANNOT COPY THE TARGET'S MODE"; exit 1; }
  # Last check before the rename: the backup must be the snapshot, so nothing changed meanwhile.
  # Only an edit in the instant between this check and the rename can still be lost.
  cmp -s "$SNAP" "$BACKUP_TMP" && cmp -s "$SNAP" "$TARGET" \
    || { echo "$TARGET CHANGED WHILE INSTALLING — refusing; target unchanged"; exit 1; }
  mv "$BACKUP_TMP" "$BACKUP" && mv "$TMP" "$TARGET" || { echo "REPLACE FAILED"; exit 1; }
fi

# Final check on whichever path ran, including create; the result is reported only after it.
one_new_block "$TARGET" || { echo "VERIFY FAILED — marker counts are wrong after write"; exit 1; }
echo "$RESULT"
exit 0
