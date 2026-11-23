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
how, in several steps.

### Why it matters

A rule in two places drifts, and the reviewers of PR #5 found the drift in both directions.

### Notes for the work

The programme's next step. Keep each rule in one owner, state it as policy, move the decisions
to a project instructions file, and leave the standards the user's standing authorizations.

**Source:** gpt-6.2-astra:high, gemini-4-argon-high — external review of dev-setup PR #5, passes 1, 3 and 4, 2026-11-22.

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

---

<a id="enh-13"></a>

## ENH-13 — make ROADMAP's pointers and status match this repository

**Priority:** Low · **Effort:** ~1 hour
**Where:** [ROADMAP.md](ROADMAP.md) · **Regression net:** none (docs)

### What it is

ROADMAP says priority and kind definitions are in ENHANCEMENTS and OPEN_QUESTIONS, which
have none. It does not point at the phase record that covers this repository's phases (kept in
dev-skills). Its Status describes a queue that the index does not hold.

### Why it matters

A reader starting here follows links to definitions that are not there.

### Notes for the work

Add the template's scale sections to the two files, a pointer to the phase record, and a
Status that matches the index.

**Source:** gpt-6.2-astra:high, gemini-4-argon-high — external review of dev-setup PR #5, passes 3 and 4, 2026-11-22.
