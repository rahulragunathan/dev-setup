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
  ! grep -qi 'approved checkpoints' "$CLAUDE" || false
}

@test "the phase gate names no stash" {
  # Fails if the gate rule loses its pushed, clean or ready result, stops putting
  # phase-workflow's retrospective and reviews first, narrows the missing-skill ask to fewer
  # than every sign-off hand-off (a PR opened ready, one marked ready, a first or a revised
  # commit), or argues from stash; or if the edit-after-sign-off rule stops sending the new
  # commit through the reviews before review is re-requested.
  R="$(rule 'The phase gate is a PR' "$CORE")" || false
  [[ "$R" == *"pushed"* ]] || false
  [[ "$R" == *"clean"* ]] || false
  [[ "$R" == *"ready for review"* ]] || false
  [[ "$R" != *"stash"* ]] || false
  [[ "$R" == *"dev-skills:phase-workflow"*"retrospective and reviews come first"* ]] || false
  [[ "$R" == *"Without that skill, ask me before any sign-off hand-off"* ]] || false
  [[ "$R" == *"opening a phase PR as ready"* ]] || false
  [[ "$R" == *"marking one ready"* ]] || false
  [[ "$R" == *"presenting the PR head for its first sign-off or a revised commit"* ]] || false
  [[ "$R" == *"the draft PR marked ready"* ]] || false
  ! grep -qi 'stash' "$CORE" || false
  E="$(rule 'Any edit while waiting for sign-off' "$CORE")" || false
  [[ "$E" == *"invalidates the approval"* ]] || false
  [[ "$E" == *"Re-request review on the new commit once the phase gate's reviews have covered it"* ]] || false
}

@test "the strong-model tier lists no code review" {
  # Fails if the tiering rule is gone, or if it or any line naming a model sends code review to
  # a subagent, which the subagent rule forbids.
  R="$(rule 'Haiku for read-only' "$CLAUDE")" || false
  [[ "$R" == *"Sonnet"* ]] || false
  [[ "$R" == *"strong model"* ]] || false
  [[ "$R" != *"code review"* ]] || false
  # A separate line that sends code review to a named model is the same contradiction.
  ! grep -iE 'strong model|opus|sonnet|haiku' "$CLAUDE" | grep -qi 'code review' || false
}

@test "the trailer source rule lives in core only" {
  # Fails if core loses the rule (the model that wrote the commit, taken from what the tool
  # states and never from recall, or ask), or if claude.md states the source a second time.
  R="$(rule 'Co-Authored-By' "$CORE")" || false
  [[ "$R" == *"the model that wrote that commit"* ]] || false
  [[ "$R" == *"does not state it, ask"* ]] || false
  [[ "$R" == *"Take the name from what the tool states, never from your own recall"* ]] || false
  rule 'Co-Authored-By' "$CLAUDE" >/dev/null || false
  ! grep -qiE 'does not state it, ask|comes from the harness|harness states|own recall|what the tool states' "$CLAUDE" || false
}

@test "the Red: procedure lives in phase-workflow" {
  # Fails if core drops the failure-condition rule, its owner, or the duty to have red
  # evidence for every test a phase adds or changes, or keeps the Red: procedure itself.
  R="$(rule 'failure condition before you write it' "$CORE")" || false
  [[ "$R" == *"dev-skills:phase-workflow"* ]] || false
  [[ "$R" == *"Every test a phase adds or materially changes needs red evidence"* ]] || false
  ! grep -qiE '(^|[^a-z])red:' "$CORE" || false
}

@test "the AGENTS.md rule says when Claude Code skips it" {
  # Fails if the rule stops saying Claude Code reads AGENTS.md by default unless one of three
  # files is present, or drops the working-directory lookup, the importer beside AGENTS.md, or
  # the exemption for the user file.
  R="$(rule 'keep their instructions in `AGENTS.md`' "$CORE")" || false
  [[ "$R" == *'Under its default setting, Claude Code reads it too, unless a `CLAUDE.md`, `.claude/CLAUDE.md` or `CLAUDE.local.md`'* ]] || false
  [[ "$R" == *"in the working directory or a folder above it"* ]] || false
  [[ "$R" == *'beside `AGENTS.md`'*'`@AGENTS.md`'* ]] || false
  [[ "$R" == *'`~/.claude/CLAUDE.md` does not count'* ]] || false
}

@test "a known issue's ID goes in its branch name" {
  # Fails if the roadmap rule stops requiring a KI's ID in the name of the branch that fixes
  # it, or spells the ID differently from the KNOWN_ISSUES template.
  R="$(rule 'only when I ask for them' "$CORE")" || false
  [[ "$R" == *'A branch that fixes a known issue carries its ID in its name: `bugfix/ki-nn-<slug>`'* ]] || false
}

@test "shell scripts keep Python in a module" {
  # Fails if core loses the rule that logic longer than a couple of lines goes in a Python module
  # run with python3 -I, not inline in a shell script.
  R="$(rule 'Keep Python out of shell scripts' "$CORE")" || false
  [[ "$R" == *"longer than a couple of lines goes in a Python module"* ]] || false
  [[ "$R" == *'`python3 -I`'* ]] || false
}

@test "long shell in a skill goes in a script" {
  # Fails if core loses the rule that a skill's shell block past about 15 lines, or with control
  # flow, goes in a script beside the skill or doc that owns it, called with flags; that the
  # script finds its siblings from its own path; that no step relies on shell state an earlier
  # call set; or the inline exception, its cloud setup example and its reason.
  R="$(rule 'Keep long shell out of skills' "$CORE")" || false
  [[ "$R" == *"past about 15 lines, or with control flow, goes in a script beside the skill or doc that owns it, which the doc calls with flags"* ]] || false
  [[ "$R" == *"no step relies on a variable, a working folder or other shell state an earlier call set"* ]] || false
  [[ "$R" == *"finds its siblings from its own path"* ]] || false
  [[ "$R" == *"an agent's shell calls may each start a new shell"* ]] || false
  [[ "$R" == *"A snippet that runs before its script can be reached stays inline, such as the cloud setup snippet"* ]] || false
  [[ "$R" == *"before any repository is there to hold a script"* ]] || false
}

@test "a built-in review returning does not end the turn" {
  # Fails if the Claude Code section loses the rule that /simplify, /code-review and
  # /security-review returning is not a stopping point inside a larger task, that the report
  # shapes the output and not when work stops, that the next step follows through the external
  # review, or the three reasons a turn may end.
  R="$(rule 'A built-in review returning does not end the turn' "$CLAUDE")" || false
  [[ "$R" == *'`/simplify`, `/code-review` and `/security-review`'* ]] || false
  [[ "$R" == *"when it runs as a step of a larger task"* ]] || false
  [[ "$R" == *"says its final reply must be the report alone"* ]] || false
  [[ "$R" == *"That shapes the pass's output, not when work stops"* ]] || false
  [[ "$R" == *"record it as the step's artifact where the task keeps one"* ]] || false
  [[ "$R" == *"act on its findings, and go straight to the next step"* ]] || false
  [[ "$R" == *"through the external review"* ]] || false
  [[ "$R" == *"the gate, a decision that is mine, or a blocker"* ]] || false
}

@test "the real sources install cleanly" {
  # Fails if the installer refuses the real files, writes an unbalanced block, installs
  # anything but core and the Claude file joined by one blank line, or is not idempotent on
  # them. That core opens with the covering line is the first test's job.
  [ -n "${BATS_TEST_TMPDIR:-}" ] && [ -d "$BATS_TEST_TMPDIR" ] || false
  local target="$BATS_TEST_TMPDIR/CLAUDE.md"
  run bash "$REPO/install-standards.sh" "$CORE" "$CLAUDE" "$target"
  [ "$status" -eq 0 ] || false
  [ "$output" = "created" ] || false
  [ "$(grep -cxF '<!-- >>> global standards (managed by dev-setup) >>> -->' "$target")" -eq 1 ] || false
  [ "$(grep -cxF '<!-- <<< global standards <<< -->' "$target")" -eq 1 ] || false
  # The block between the markers is core, a blank line, then the Claude file, all of both.
  python3 -I -c '
import sys
core, tool, target = (open(p).read() for p in sys.argv[1:4])
block = target.split("managed by dev-setup) >>> -->\n", 1)[1].split("\n<!-- <<< global standards", 1)[0]
sys.exit(0 if block == core.rstrip("\n") + "\n\n" + tool.rstrip("\n") else "installed block differs from the sources")' \
    "$CORE" "$CLAUDE" "$target" || false
  run bash "$REPO/install-standards.sh" "$CORE" "$CLAUDE" "$target"
  [ "$status" -eq 0 ] || false
  [ "$output" = "already current" ] || false
}

@test "the installed standards pass the lint" {
  # Fails if the joined block is Markdown the repository's lint config rejects.
  command -v markdownlint-cli2 >/dev/null || skip "markdownlint-cli2 not installed"
  [ -n "${BATS_TEST_TMPDIR:-}" ] && [ -d "$BATS_TEST_TMPDIR" ] || false
  local target="$BATS_TEST_TMPDIR/CLAUDE.md"
  bash "$REPO/install-standards.sh" "$CORE" "$CLAUDE" "$target" >/dev/null
  run markdownlint-cli2 --config "$REPO/markdownlint.jsonc" "$target"
  [ "$status" -eq 0 ] || false
}
