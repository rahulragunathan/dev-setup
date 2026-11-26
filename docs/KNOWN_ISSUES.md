# Known Issues

Open defects, most severe first. [ROADMAP.md](ROADMAP.md) carries the one-line index; this
file carries enough detail to pick an item up without digging.

Each entry has a stable ID — use it in branch names (`bugfix/ki-02-<slug>`) and in the
CHANGELOG entry that closes it. How an entry enters and closes is in [ROADMAP.md](ROADMAP.md).

`roadmap.py check` reads these levels, Severity and Likelihood below, in row order, from the
template bundled with `project-docs`. In a project's own copy the two tables are for reading:
editing them changes nothing.

## Severity

| Level | Means |
| ------- | ------- |
| **Critical** | Loses or corrupts data, or sends wrong information to real recipients. |
| **High** | Silently produces a wrong result, or reports success without doing the work. |
| **Medium** | Wrong under conditions the operator can notice or work around. |
| **Low** | Cosmetic, or wrong in a field nothing consumes. |

**Severity is the consequence if it fires, and nothing about how often.**

## Likelihood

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

<a id="ki-07"></a>

## KI-07 — a new target's staged copy can be read or replaced before it is published

**Severity:** High
**Likelihood:** Rare
**Where:** [install-standards.sh](../install-standards.sh) — `os.O_CREAT | os.O_EXCL | os.O_WRONLY`

### What happens

The staged copy of a new target is created beside it, at the mode the target will have, so in a
shared folder another user can read it while it is written, or after a failed publish until
cleanup runs. Where another user can replace entries in that folder, the staged name can stop
naming the file the installer wrote, and `ln` then publishes their file as the standards. A
missing folder is now created under the caller's umask, which can make it such a folder. The
kernel applies the folder's default ACL to the copy and to a new folder, but no test checks
either, since macOS has no POSIX default ACLs.

### Example scenario

A target in a group-writable folder on Linux: the half-written `CLAUDE.md.new.<hex>` is readable
by the group for the moment the write takes.

### Notes for a fix

Stage in a private folder on the same file system that inherits the parent's default ACL, or
publish only from a folder other users cannot write. Add Linux tests comparing the target's and a
new folder's ACL and mode with ones created directly in the same parent.

**Source:** gpt-6.2-astra:high — dev-skills 2.2.0 phase review passes 5 and 6, 2026-11-23.

---

<a id="ki-05"></a>

## KI-05 — install-standards.sh has edge cases at the target and in file modes

**Severity:** High
**Likelihood:** Rare
**Where:** [install-standards.sh](../install-standards.sh) — `ln "$STAGE" "$TARGET"`

### What happens

If a folder, or a link to one, appears at the target or the backup name, `ln` and `mv` place
the file inside it instead of failing. A change to the target's permissions alone passes both
byte comparisons, and the mode is read once, so a tightened mode can be loosened by the rename.

### Example scenario

A folder named `CLAUDE.md` appears in `~/.claude/` while the installer runs; the new file is
placed inside it, and the real target is never written.

### Notes for a fix

Refuse a folder at either name, and copy and compare the mode at the last check. (Staging at the
caller's umask and reading the mode with Python shipped in 1.2.0.)

**Source:** gpt-6.2-astra:high, gemini-4-carbon-high — dev-skills 2.2.0 phase review pass 3, 2026-11-23; rated High in dev-setup 1.3.0 review pass 2 (a loosened mode is published silently).

---

<a id="ki-03"></a>

## KI-03 — the private-folder helper still reports "no folders are blocked" when it cannot know

**Severity:** Medium
**Likelihood:** Likely
**Where:** [blocked_folders.py](../claude-setup/blocked_folders.py) — `not set up: no list at`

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

---

<a id="ki-06"></a>

## KI-06 — bootstrap calls any osv-scanner that fails its probe old

**Severity:** Low
**Likelihood:** Rare
**Where:** [bootstrap.sh](../bootstrap.sh) — `osv-scanner is older than v2`

### What happens

A v2 scanner that cannot start, or whose help command fails for another reason, is reported as
older than v2, and the upgrade it suggests does not help.

### Example scenario

A broken Homebrew bottle fails to load; setup says to upgrade, and the upgrade changes nothing.

### Notes for a fix

Report "older than v2" only when the version says so, and the failed probe otherwise.

**Source:** gpt-6.2-astra:high, gemini-4-carbon-high — dev-skills 2.2.0 phase review pass 3, 2026-11-23.

---

<a id="ki-12"></a>

## KI-12 — the settings helpers trust every writer to the folders they use

**Severity:** Low
**Likelihood:** Rare
**Where:** [blocked_folders.py](../claude-setup/blocked_folders.py) — `blocked-folders.rules")`

### What happens

The helpers resolve paths by name each time they open a file. A process that can write to
`~/.claude`, to the folder a linked `settings.json` points into, or to the synced plugin folders
can swap a file or a link between two of those opens, so a check and the open that follows can
see different files: the helper can then write to a different target and report success. A
settings link pointed at another profile mid-run is the ordinary case of this. An editor that saves
by unlinking and recreating `settings.json` can also land between `deny-plugin-connectors`' read
and its `stat`, which ends the run with exit 1 instead of a retry.

### Example scenario

A process that can write to `plugins/synced` relinks a plugin folder between the containment
check and the manifest's open, so a manifest from elsewhere names what gets denied.

### Notes for a fix

Open each folder once and work relative to its descriptor (`dir_fd`), refusing a folder others
can write to, and resolve the settings link again just before the rename.

**Source:** gpt-6.2-astra:high, gemini-4-neon-high — dev-setup 1.4.0 plan review and phase review passes 1 to 4, 2026-11-26.

---

<a id="ki-13"></a>

## KI-13 — the settings helpers drop a settings file's group, ACL and extended attributes

**Severity:** Low
**Likelihood:** Rare
**Where:** [blocked_folders.py](../claude-setup/blocked_folders.py) — `def stage(path, data):`

### What happens

Both helpers write a new file and rename it over `settings.json`. They copy its permission bits,
but not its group, an ACL or extended attributes, so a file the user restricted that way comes
back governed by its mode bits and the folder's group, with no message. A mode change made while
they run is also undone.

### Example scenario

The user restricts `settings.json` with an ACL; the next `/claude-setup` run replaces it with a
file that has only the mode bits.

### Notes for a fix

Copy ACLs and extended attributes onto the staged file, and include the mode in the final
compare.

**Source:** gpt-6.2-astra:high — dev-setup 1.4.0 phase review passes 1 to 3, 2026-11-26.

---

<a id="ki-14"></a>

## KI-14 — step 2's quiet check accepts NaN and can block on a FIFO

**Severity:** Low
**Likelihood:** Rare
**Where:** [SKILL.md](../claude-setup/SKILL.md) — `Validate after writing`

### What happens

The quiet check parses `settings.json` with Python's default decoder, which accepts `NaN` and
`Infinity`, so it prints `valid` for a file Claude Code rejects, and every setting in it is then
disabled. It also opens the file without checking its type, so a FIFO there blocks it.

### Example scenario

A hand edit leaves `"x": NaN` in `settings.json`; the check says `valid` and the user moves on.

### Notes for a fix

Reject `NaN` and `Infinity` with `parse_constant`, and check the file is regular before opening
it; past a couple of lines, that belongs in a module beside the helpers.

**Source:** gpt-6.2-astra:high — dev-setup 1.4.0 phase review pass 3, 2026-11-26.

---

<a id="ki-15"></a>

## KI-15 — a stopped run, then a hand-written copy of an old rule, can lose that copy

**Severity:** Low
**Likelihood:** Rare
**Where:** [blocked_folders.py](../claude-setup/blocked_folders.py) — `def publish(target, snapshot, data, state_path, record):`

### What happens

`blocked-folders` writes the settings, then its record. If a run stops between the two, the record
still names the rules the run had just removed. Should the user then write one of those rules back
by hand, the next run that no longer lists its folder removes it as the script's own.

### Example scenario

A run that drops folder A is killed after its settings write; the user re-adds A's `Read` rule by
hand; a later run removes it.

### Notes for a fix

Write a record entry's removal before the settings write, or warn when the record names rules the
settings no longer hold. Four review passes on a fuller recovery protocol found it fragile, so
weigh any fix against that.

**Source:** gpt-6.2-astra:high, gemini-4-neon-high — dev-setup 1.4.0 phase review passes 1 to 3, 2026-11-26.

---

<a id="ki-08"></a>

## KI-08 — the Python isolation test misses the --adopt path

**Severity:** Low
**Likelihood:** Rare
**Where:** [install-standards.bats](../tests/install-standards.bats) — `the installer's Python never imports from the working directory`

### What happens

The test plants modules in the caller's folder and runs a new install and an update, but never
`--adopt`, and the `stat` module it shadows is already loaded when Python starts. Removing `-I`
from the adopt path, or from the update path alone, would leave it green.

### Example scenario

A later edit drops `-I` from the heredoc call that reads the target; every test still passes.

### Notes for a fix

Exercise each of the three Python calls on its own, each with a planted module it really imports.

**Source:** gpt-6.2-astra:high, gemini-4-neon-high — dev-skills 2.2.0 phase review pass 6, 2026-11-23.
