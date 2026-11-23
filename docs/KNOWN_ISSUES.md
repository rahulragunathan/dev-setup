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

<a id="ki-03"></a>

## KI-03 — the private-folder helper still reports "no folders are blocked" when it cannot know

**Severity:** Medium
**Likelihood:** Likely
**Where:** [blocked-folders.sh](../claude-setup/blocked-folders.sh) — `not set up: no list at`

### What happens

For a missing list, `blocked-folders.sh` exits before reading settings and says no folders
are blocked, and step 2c repeats it, while step 6 now says earlier rules are kept; on a fresh
machine there are none. For an empty list it says the same, though the user's own deny rules
survive the reconcile.

### Example scenario

One setup run tells the user both "no folders are blocked" and "earlier rules are kept".

### Notes for a fix

Have the helper say which case it saw: no list and settings untouched; an empty list and its
own rules removed. Report that wording in steps 2c and 6, and test the message, not its prefix. The 1.1.0
CHANGELOG note says the missing-list report is fixed; only step 6 changed, so correct that
note with the fix.

**Source:** gpt-6.2-astra:high, gemini-4-argon-high (missing list), gpt-6.2-astra:high (empty list) — external review of dev-setup PR #5, pass 3, 2026-11-22.

---

<a id="ki-04"></a>

## KI-04 — ROADMAP promises definitions and a queue it does not have

**Severity:** Low
**Likelihood:** Almost always
**Where:** [ROADMAP.md](ROADMAP.md) — `Priority definitions and full detail`

### What happens

ROADMAP says priority and kind definitions are in ENHANCEMENTS and OPEN_QUESTIONS, which have
none, and its Status describes a queue the index does not hold. It also has no pointer to the
phase record that covers this repository's phases (kept in dev-skills).

### Example scenario

A reader follows "Priority definitions and full detail" and finds no definitions.

### Notes for a fix

Add the template's scale sections to the two files, a Status that matches the index, and a
pointer to the phase record. This was ENH-13; a claim a reader can check and find false is a
defect.

**Source:** gpt-6.2-astra:high — external review of dev-setup PR #5, pass 3, 2026-11-22; reclassified after pass 5.
