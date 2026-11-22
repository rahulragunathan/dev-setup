# Known Issues

Open defects, most severe first. [ROADMAP.md](ROADMAP.md) carries the one-line index; this
file carries enough detail to pick an item up without digging.

Each entry has a stable ID — use it in branch names (`bugfix/ki-02-<slug>`) and in the
CHANGELOG entry that closes it. When fixed, delete it from here and from the ROADMAP index;
the record lives in [CHANGELOG.md](../CHANGELOG.md). IDs are never reused.

## Severity

`roadmap.py check` reads these levels, in row order, from the template bundled with
`project-docs`. In a project's own copy this table is for reading: editing it changes nothing.

| Level | Means |
| ------- | ------- |
| **Critical** | Loses or corrupts data, or sends wrong information to real recipients. |
| **High** | Silently produces a wrong result, or reports success without doing the work. |
| **Medium** | Wrong under conditions the operator can notice or work around. |
| **Low** | Cosmetic, or wrong in a field nothing consumes. |

**Severity is the consequence if it fires, and nothing about how often.**

## Likelihood

`roadmap.py check` reads these levels, in row order, from the template bundled with
`project-docs`. In a project's own copy this table is for reading: editing it changes nothing.

| Level | Means |
| ------- | ------- |
| **Almost always** | Anyone following the documented workflow hits it. |
| **Likely** | Hit whenever a common condition holds — a second machine, an overlapping run, a particular option. |
| **Rare** | Needs an unusual trigger, or only bites in combination with another failure. |

**Judge the harm, not the code path.** A wrong value computed on every run is `Rare` when it only
misleads after something else has already failed, and **a defect that is always present but
harmful only in combination is `Rare`**. Conversely, if a documented step is what triggers it,
that is `Almost always` for everyone who follows the step, however unusual it looks from outside.

**Rate both, because one number cannot carry both.** `Rare · Critical` and `Almost always · Low`
are opposite kinds of work — the first is a landmine, the second is friction — and a single
rating hides which you are looking at. Both still get fixed.

---

<a id="ki-01"></a>

## KI-01 — the test suites can act on real paths from the caller's environment

**Severity:** High
**Likelihood:** Rare
**Where:** [bootstrap.bats](../tests/bootstrap.bats) — `HOME="$T/home" PATH="$T/bin:/usr/bin:/bin" run /bin/bash`, [deny-plugin-connectors.bats](../claude-setup/tests/deny-plugin-connectors.bats) — `export HOME="$TEST_TMP/home"`

### What happens

The suites fake `HOME` and `PATH` but inherit `CODE_ROOT`, `CODEX_SKILLS_DIR` and
`CLAUDE_CONFIG_DIR`. `bootstrap.sh` links into `CODEX_SKILLS_DIR`, and
`deny-plugin-connectors.sh` prefers `CLAUDE_CONFIG_DIR` over the fake home, so a test can write
to the real folders those variables name.

### Example scenario

The README tells the user to set `CODEX_SKILLS_DIR`. Running `bats tests/` in that shell can
repoint real Codex skill links into a temporary tree that teardown then deletes.

### Notes for a fix

Unset or bind all three variables in each suite's `setup`, and let a test opt into a fixture
path explicitly.

**Source:** gpt-6.2-astra:high — external review of dev-setup PR #5, pass 1, 2026-11-22.

---

<a id="ki-02"></a>

## KI-02 — a missing private-folder list is reported as "nothing blocked"

**Severity:** Low
**Likelihood:** Rare
**Where:** [SKILL.md](../claude-setup/SKILL.md) — `end the report by saying that no private folders are blocked on`

### What happens

Step 6 tells the agent to report that no private folders are blocked when step 2c found no
list. `blocked-folders.sh` exits before changing anything when the list is missing, so the
rules from an earlier run are still in place.

### Example scenario

On a machine whose list file was moved, setup reports "no private folders are blocked" while
the old deny rules still apply. The user believes the folders are readable.

### Notes for a fix

Report a missing list as "existing rules kept; coverage not checked", and keep the empty-list
message for a run that reconciled.

**Source:** gpt-6.2-astra:high — external review of dev-setup PR #5, pass 1, 2026-11-22.
