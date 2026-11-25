#!/usr/bin/env bats
#
# The standards text itself. Each test names the condition that turns it red. A check that a
# phrase is gone is paired with a check that the rule it guarded is still there, so deleting
# the rule fails as surely as restating it.

setup() {
  local here; here="$(cd "$(dirname "$BATS_TEST_FILENAME")" && pwd)"
  export REPO="$(dirname "$here")"
  export CORE="$REPO/standards/core.md" CLAUDE="$REPO/standards/claude.md"
  export TEST_TMP="$(mktemp -d)"
}

teardown() { [ -n "${TEST_TMP:-}" ] && rm -rf "$TEST_TMP"; }

COVERING="Where a rule names a skill, load it when the rule applies: it holds the full procedure. If the skill is not available, the rule as written here still holds. Follow it, say once per missing skill that it is missing, and don't rebuild its procedure from memory. Ask me before any action whose authority, prerequisites or completion this text does not settle."

# The first paragraph after the title, joined onto one line.
first_paragraph() {
  python3 -I -c '
import re, sys
text = open(sys.argv[1]).read()
body = text.split("# Global standards\n", 1)[1].lstrip("\n")
print(re.sub(r"\s+", " ", body.split("\n\n", 1)[0]).strip())' "$1"
}

@test "core opens with the covering line" {
  # Fails if the first paragraph under the title is not the covering line, word for word.
  [ "$(first_paragraph "$CORE")" = "$COVERING" ] || false
}

@test "only the main agent reaches origin" {
  # Fails if subagents may push, merge or tag, if origin is not reached through the main
  # agent, or if the stale "approved checkpoints" wording is back.
  grep -q 'never push, merge, tag' "$CLAUDE" || false
  grep -q 'through the main agent' "$CLAUDE" || false
  ! grep -qi 'approved checkpoints' "$CLAUDE" || false
}

@test "the phase gate names no stash" {
  # Fails if the phase-gate rule is gone, or if it still argues from stash.
  GATE="$(grep 'phase gate' "$CORE" || true)"
  [[ "$GATE" == *"ready for review"* ]] || false
  [[ "$GATE" != *"stash"* ]] || false
}

@test "the strong-model tier lists no code review" {
  # Fails if the tiering rule is gone, or if it sends code review to a subagent, which the
  # subagent rule forbids.
  TIER="$(grep 'Haiku' "$CLAUDE" | grep 'Sonnet' || true)"
  [ -n "$TIER" ] || false
  [[ "$TIER" == *"strong model"* ]] || false
  [[ "$TIER" != *"code review"* ]] || false
}

@test "the trailer source rule lives in core only" {
  # Fails if core loses the rule (the model that wrote the commit, as the tool states it, or
  # ask), or if claude.md states it a second time.
  grep 'Co-Authored-By' "$CORE" | grep -q 'does not state it, ask' || false
  [ "$(grep -c 'Co-Authored-By' "$CLAUDE")" -eq 1 ] || false
  ! grep -qi 'does not state it, ask' "$CLAUDE" || false
}

@test "the Red: procedure lives in phase-workflow" {
  # Fails if core drops the failure-condition rule or its owner, or keeps the Red: procedure
  # that phase-workflow owns.
  grep -q 'failure condition' "$CORE" || false
  grep -q 'dev-skills:phase-workflow' "$CORE" || false
  ! grep -q 'Red:' "$CORE" || false
}

@test "the real sources install cleanly" {
  # Fails if the installer refuses the real files, writes an unbalanced block, is not
  # idempotent on them, or produces Markdown the lint rejects.
  local target="$TEST_TMP/CLAUDE.md"
  run bash "$REPO/install-standards.sh" "$CORE" "$CLAUDE" "$target"
  [ "$status" -eq 0 ] || false
  [ "$output" = "created" ] || false
  [ "$(grep -cxF '<!-- >>> global standards (managed by dev-setup) >>> -->' "$target")" -eq 1 ] || false
  [ "$(grep -cxF '<!-- <<< global standards <<< -->' "$target")" -eq 1 ] || false
  run bash "$REPO/install-standards.sh" "$CORE" "$CLAUDE" "$target"
  [ "$status" -eq 0 ] || false
  [ "$output" = "already current" ] || false
  command -v markdownlint-cli2 >/dev/null || skip "markdownlint-cli2 not installed"
  run markdownlint-cli2 --config "$REPO/markdownlint.jsonc" "$target"
  [ "$status" -eq 0 ] || false
}
