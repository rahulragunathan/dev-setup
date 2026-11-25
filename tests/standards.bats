#!/usr/bin/env bats
#
# The standards text itself. Each test names the condition that turns it red. A check that a
# phrase is gone is paired with a check, on the same rule, that the rule is still there, so
# deleting the rule fails as surely as restating it.

setup() {
  local here; here="$(cd "$(dirname "$BATS_TEST_FILENAME")" && pwd)"
  REPO="$(dirname "$here")"
  CORE="$REPO/standards/core.md" CLAUDE="$REPO/standards/claude.md"
}

COVERING="Where a rule names a skill, load it when the rule applies: it holds the full procedure. If the skill is not available, the rule as written here still holds. Follow it, say once per missing skill that it is missing, and don't rebuild its procedure from memory. Ask me before any action whose authority, prerequisites or completion this text does not settle."

# The paragraph after the title, joined onto one line. The title must be the file's first line.
first_paragraph() {
  python3 -I -c '
import re, sys
lines = open(sys.argv[1]).read().split("\n")
if lines[0] != "# Global standards": sys.exit("title is not the first line")
body = "\n".join(lines[1:]).lstrip("\n")
print(re.sub(r"\s+", " ", body.split("\n\n", 1)[0]).strip())' "$1"
}

# The one bullet line that holds a phrase; fails unless exactly one does.
rule() {
  local hits; hits="$(grep -F -- "$1" "$2" || true)"
  [ -n "$hits" ] && [ "$(printf '%s\n' "$hits" | wc -l | tr -d ' ')" -eq 1 ] || return 1
  printf '%s' "$hits"
}

@test "core opens with the covering line" {
  # Fails if the title is not the first line, or the paragraph after it is not the covering
  # line, word for word.
  [ "$(first_paragraph "$CORE")" = "$COVERING" ] || false
}

@test "only the main agent reaches origin" {
  # Fails if the subagent rule stops forbidding push, merge, tag or the default branch, stops
  # routing origin through the main agent, or brings back "approved checkpoints".
  R="$(rule 'Subagents may commit their own task' "$CLAUDE")" || false
  [[ "$R" == *"never push, merge, tag, or touch the default branch"* ]] || false
  [[ "$R" == *"through the main agent"* ]] || false
  [[ "$R" != *"approved checkpoints"* ]] || false
}

@test "the phase gate names no stash" {
  # Fails if the gate rule loses its pushed, clean or ready condition, or argues from stash.
  R="$(rule 'phase gate' "$CORE")" || false
  [[ "$R" == *"pushed"* ]] || false
  [[ "$R" == *"clean"* ]] || false
  [[ "$R" == *"ready for review"* ]] || false
  [[ "$R" != *"stash"* ]] || false
}

@test "the strong-model tier lists no code review" {
  # Fails if the tiering rule is gone, or if it sends code review to a subagent, which the
  # subagent rule forbids.
  R="$(rule 'Haiku for read-only' "$CLAUDE")" || false
  [[ "$R" == *"Sonnet"* ]] || false
  [[ "$R" == *"strong model"* ]] || false
  [[ "$R" != *"code review"* ]] || false
}

@test "the trailer source rule lives in core only" {
  # Fails if core loses the rule (the model that wrote the commit, as the tool states it, or
  # ask), or if claude.md states where the name comes from a second time.
  R="$(rule 'Co-Authored-By' "$CORE")" || false
  [[ "$R" == *"the model that wrote that commit"* ]] || false
  [[ "$R" == *"does not state it, ask"* ]] || false
  C="$(rule 'Co-Authored-By' "$CLAUDE")" || false
  [[ "$C" != *"does not state it, ask"* ]] || false
  [[ "$C" != *"comes from the harness"* ]] || false
  [[ "$C" != *"own recall"* ]] || false
}

@test "the Red: procedure lives in phase-workflow" {
  # Fails if core drops the failure-condition rule, drops its owner from that rule, or keeps
  # the Red: procedure that phase-workflow owns.
  R="$(rule 'failure condition before you write it' "$CORE")" || false
  [[ "$R" == *"dev-skills:phase-workflow"* ]] || false
  ! grep -q 'Red:' "$CORE" || false
}

@test "the real sources install cleanly" {
  # Fails if the installer refuses the real files, writes an unbalanced block, drops the
  # covering line from the installed text, or is not idempotent on them.
  local target="$BATS_TEST_TMPDIR/CLAUDE.md"
  run bash "$REPO/install-standards.sh" "$CORE" "$CLAUDE" "$target"
  [ "$status" -eq 0 ] || false
  [ "$output" = "created" ] || false
  [ "$(grep -cxF '<!-- >>> global standards (managed by dev-setup) >>> -->' "$target")" -eq 1 ] || false
  [ "$(grep -cxF '<!-- <<< global standards <<< -->' "$target")" -eq 1 ] || false
  grep -qF 'Where a rule names a skill, load it when the rule applies' "$target" || false
  run bash "$REPO/install-standards.sh" "$CORE" "$CLAUDE" "$target"
  [ "$status" -eq 0 ] || false
  [ "$output" = "already current" ] || false
}

@test "the installed standards pass the lint" {
  # Fails if the joined block is Markdown the repository's lint config rejects.
  command -v markdownlint-cli2 >/dev/null || skip "markdownlint-cli2 not installed"
  local target="$BATS_TEST_TMPDIR/CLAUDE.md"
  bash "$REPO/install-standards.sh" "$CORE" "$CLAUDE" "$target" >/dev/null
  run markdownlint-cli2 --config "$REPO/markdownlint.jsonc" "$target"
  [ "$status" -eq 0 ] || false
}
