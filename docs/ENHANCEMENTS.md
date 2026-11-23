# Enhancements

Moved from localclaude at `7d7272d` when this skill got its own repo. IDs are unchanged and are never reused.

---

<a id="enh-12"></a>

## ENH-12 — the deep cut: each rule stated once, as policy

**Priority:** High · **Effort:** ~1 day
**Where:** [core.md](../standards/core.md) — `One fact, one place, and docs split by tense`, [claude.md](../standards/claude.md) — `Three uses, and only three`

### What it is

The standards restate rules the dev-skills skills own (branch publication, sign-off, the PR
gate, release numbering, the roadmap lifecycle, `/simplify`), state some twice within the
installed file (the trailer model, the doc sweep, secrets on a command line), and explain git
and shell behaviour instead of stating policy. The README keeps "Decisions taken and not taken",
one of them stale. `claude.md` lists "code review" as strong-model subagent work while its own
subagent rule forbids verification by subagent, says origin is reached only "at my approved
checkpoints" though phase tasks push as they go, and the gate rationale still mentions stash. Later
review passes added three more: the red-evidence line names one of the three mutation triggers
`phase-workflow` uses; `docs/KNOWN_ISSUES.md` (from the template) states its scale note twice and
repeats ROADMAP's lifecycle rule; and `claude-setup` restates why settings are never printed, and
how, in several steps. The 1.1.0 CHANGELOG line on `Red:` lines omits the mutation alternative,
and the duplicated scale note comes from the `KNOWN_ISSUES` template in dev-skills'
`project-docs`, so the template needs the same fix.

### Why it matters

A rule in two places drifts, and the reviewers of PR #5 found the drift in both directions.

### Notes for the work

The programme's next step. Keep each rule in one owner, state it as policy, move the decisions
to a project instructions file, and leave the standards the user's standing authorizations.

**Source:** gpt-6.2-astra:high, gemini-4-argon-high — external review of dev-setup PR #5, passes 1, 3 and 4, 2026-11-22.

---

<a id="enh-14"></a>

## ENH-14 — make the leak tests fail when their nested setup fails

**Priority:** Low · **Effort:** ~1 hour
**Where:** [bootstrap.bats](../tests/bootstrap.bats) — `declare -f setup teardown` · **Regression net:** the five suites

### What it is

Each suite's KI-01 test runs `setup` again in a child shell. A command that fails before
`setup`'s last line is ignored, `setup`'s errors are hidden, and a failed `setup` skips
`teardown`.

### Why it matters

A broken fixture could read as a passing isolation check, and leave a temporary folder.

### Notes for the work

Run the child with `set -e` and a `teardown` trap, keep `setup`'s errors, and share one helper
across the five suites.

**Source:** gpt-6.2-astra:high, gemini-4-neon-high — external review of dev-setup PR #5, pass 5, 2026-11-22.

---

<a id="enh-11"></a>

## ENH-11 — reconcile an existing global markdownlint config instead of skipping it

**Priority:** Low · **Effort:** ~1 hour
**Where:** [bootstrap.sh](../bootstrap.sh) — `[ -e "$HOME/.markdownlint.jsonc" ] ||`

### What it is

Step 3b writes `~/.markdownlint.jsonc` only when the file is absent. A machine with an existing
config keeps it, so the four rules the step says "have to be set" are not set, and a re-run
reports success.

### Why it matters

Same class as the standards block: the skill is supposed to bring a stale machine up to the
current standard, and here it silently does not. The consequence is mild — lint findings that
disagree with the house style — but the pattern is the one this skill exists to avoid.

### Notes for the work

Merge the four required keys into an existing config, preserving unrelated rules, the same way
step 2 merges `settings.json`.

**Source:** gpt-6-astra — phase review pass 5, 2026-09-08.
