# Enhancements

Moved from localclaude at `7d7272d` when this skill got its own repo. IDs are unchanged and are never reused.

---

<a id="enh-15"></a>

## ENH-15 — install dev-skills from GitHub, and give cloud sessions the standards

**Priority:** High · **Effort:** ~1 day
**Where:** [claude-setup/SKILL.md](../claude-setup/SKILL.md) — `### 4. Register the`

### What it is

`claude-setup` registers dev-skills as a local directory marketplace, which cloud sessions cannot
see, and cloud sessions never load `~/.claude/CLAUDE.md`. Register the public
`rahulragunathan/dev-skills` repository as a GitHub marketplace instead, with an update step;
add a cloud-environment setup script that installs the standards; and print the Communication
section for the claude.ai Instructions box.

### Why it matters

The user's standards and skills are missing from Claude Code on the web and in cloud sessions.

### Notes for the work

Programme step 6a. The user's GitHub connector reaches dev-setup from cloud sessions; confirm the
setup script runs with the same access before relying on it. Auto-update is off for third-party
marketplaces, so the update step runs from `claude-setup`.

**Source:** the user, 2026-11-24.

---

<a id="enh-16"></a>

## ENH-16 — close the last gaps in the standards and bootstrap tests

**Priority:** Low · **Effort:** ~1 hour
**Where:** [standards.bats](../tests/standards.bats) — `the AGENTS.md rule says when Claude Code skips it`

### What it is

Four gaps the final review pass found, each in a test rather than in the rule it guards:

- The `AGENTS.md` test checks the file list and the lookup scope apart, so it passes if "sits in
  the working directory" is inverted to "cannot be found in the working directory".
- No test guards the hand-off rule, so dropping "fix the comments in the files you touched" or
  "wherever it sits" from `standards/core.md` stays green.
- No bootstrap test fails if `setup()` again runs its `chmod` through the `python3` link to the
  host interpreter.
- The phase gate test's header comment still says "a first or a revised commit", not the PR head
  for its first sign-off.

### Why it matters

A later edit could weaken one of these rules, or reintroduce the `chmod`, with the suite green.

### Notes for the work

Match the file list and "sits in the working directory or a folder above it" as one phrase. Add a
hand-off rule test that pins both duties. For the `chmod`, put a disposable `python3` with mode
`0700` first on `PATH`, set umask `022`, run `setup()`, and check the mode is unchanged.

**Source:** gpt-6.2-astra:high, gemini-4-neon-high — external review of dev-setup PR #7, pass 5, 2026-11-26.

---

<a id="enh-17"></a>

## ENH-17 — make the mode tests prove work was done, and isolate the tests' own Python

**Priority:** Low · **Effort:** ~1 hour
**Where:** [blocked-folders.bats](../claude-setup/tests/blocked-folders.bats) — `the settings file keeps its mode`

### What it is

The two mode tests check only the exit status and the mode they set, so a helper that does nothing
passes them. And the tests' own `python3 -c` readers run without `-I`, though the shipped code
never does.

### Steps to reproduce

1. Replace each helper with `exit 0` in a scratch copy and run the two mode tests: both pass.
2. `grep -n 'python3 -c' claude-setup/tests/*.bats` lists the unisolated readers.

### Why it matters

A regression that stops the helpers writing would leave those tests green.

### Notes for the work

Assert the expected rule or connector beside the mode; add `-I` to test readers, keeping the
deliberately unisolated positive control in `tests/helpers/plant-python.bash`.

**Source:** gpt-6.2-astra:high — dev-setup 1.4.0 phase review pass 5, 2026-11-26. **Path:** happy path (tests).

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
