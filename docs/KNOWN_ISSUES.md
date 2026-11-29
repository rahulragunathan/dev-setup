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

<a id="ki-25"></a>

## KI-25 — retire-local-plugins refuses once the account sync keeps an older copy

**Severity:** High
**Likelihood:** Almost Always
**Where:** [retire_local_plugins.py](../claude-setup/retire_local_plugins.py) — `def synced_manifests(config):`

### What happens

`synced_manifests()` finds the account's copies by searching `plugins/synced/*/*/.claude-plugin/plugin.json`. The account sync keeps each older release on disk beside the new one (`dev-skills`, `dev-skills~g2`, `dev-skills~g3`), so after a plugin's second release the search finds several copies of one name, and step 4 refuses with "more than one copy of dev-skills is in the synced folder". `claude plugin list --json` already names the copy in use, in each synced plugin's `installPath`.

### Steps to reproduce

1. Add a plugin on the claude.ai account, then release it twice, so the synced folder holds `<name>`, `<name>~g2` and `<name>~g3`.
2. Run `bash claude-setup/retire-local-plugins.sh --dry-run`.
3. It refuses with "more than one copy of `<name>` is in the synced folder" and retires nothing.

### Example scenario

On a fresh Mac, set up after dev-skills has had a few releases, step 4 never runs, so the old local `dev-skills` registration keeps shadowing the account copy.

### Notes for a fix

Read each required plugin's manifest from the `installPath` that `claude plugin list --json` reports for `<name>@synced`, as `deny_plugin_connectors.py` already does, and drop the folder search. Test first: a fake synced folder holding three generations, where the listed `installPath` names the newest.

**Source:** the user's `/claude-setup` run, 2026-11-29. **Path:** happy path.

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

<a id="ki-16"></a>

## KI-16 — a deny rule added by hand between runs makes the next run rewrite both files

**Severity:** Medium
**Likelihood:** Likely
**Where:** [blocked_folders.py](../claude-setup/blocked_folders.py) — `def reconcile(deny, managed_before, wanted):`

### What happens

`reconcile()` puts every managed rule after every rule of the user's. A rule the user appends after a run changes that order, so the next run sees a change, rewrites `settings.json` and the record, and moves the user's rule to the front, though no folder was added or removed.

### Steps to reproduce

1. In a fresh HOME, list one folder and put `{}` in `settings.json`; run `blocked-folders.sh`.
2. Append `"Bash(dd:*)"` to `permissions.deny` by hand; note both files' inode numbers with `ls -i`.
3. Run `blocked-folders.sh` again. It reports nothing added or removed, yet both inodes change and
   `Bash(dd:*)` moves to the front. Expected: both files untouched.

### Example scenario

The user adds a deny rule of their own; every later `/claude-setup` run rewrites `settings.json`.

### Notes for a fix

Keep existing entries in place: remove obsolete managed rules and append missing ones only. Extend the no-op test with a hand-added rule between runs.

**Source:** gpt-6.2-astra:high — dev-setup 1.4.0 phase review pass 5, 2026-11-26. **Path:** happy path.

---

<a id="ki-24"></a>

## KI-24 — some plugin-helper tests cannot see the failure they name

**Severity:** Medium
**Likelihood:** Likely
**Where:** [deny-plugin-connectors.bats](../claude-setup/tests/deny-plugin-connectors.bats) — `the plugin list is the inventory`

### What happens

The non-synced plugin in the connector fixture has no folder or manifest, so dropping the `scope: synced` filter keeps the test green; root-level `plugin.json` is untested. The retire fake CLI accepts any arguments, the repository-mismatch test asserts only the word superpowers, and the failure test does not check that the run stopped after one call. The cloud test's `mktemp` shim ignores its arguments, so dropping `-d` stays green.

### Steps to reproduce

1. Remove `item.get("scope") == "synced"` from `inventory()`.
2. Run `deny-plugin-connectors.bats`.
3. All tests pass. One should fail.

### Example scenario

A regression in a filter or a stop rule ships with a green suite.

### Notes for a fix

Give the non-synced fixture a real folder with servers inside the synced root; add a root `plugin.json` case; make the fake CLI check flag shapes, the mismatch test check both repositories, and the failure test check one call; have the `mktemp` shim require `-d`.

**Source:** gemini-4-neon-high — plugins-from-account phase review pass 1, 2026-11-28. **Path:** happy path.

---

<a id="ki-21"></a>

## KI-21 — retire-local-plugins trusts its inputs in several edge cases

**Severity:** Medium
**Likelihood:** Rare
**Where:** [retire_local_plugins.py](../claude-setup/retire_local_plugins.py) — `def check_account(plugins, manifests):`

### What happens

Several checks are looser than the plan they carry out. The superpowers repository check reads a local copy of any scope, while only user scope is uninstalled. The `@synced` presence check does not require `scope: synced`. The marketplace path is compared as a raw string, so a relative `CLAUDE_CONFIG_DIR` or a trailing slash skips the marketplace while the link still goes. A synced manifest reached through a symlink outside the synced folder is trusted. A local manifest that is valid JSON but not an object, or an `OSError` other than a missing binary (a `claude` that is not executable, an unlink that fails), ends in a traceback. The final `ok: retired` line prints a stray `--scope`.

### Steps to reproduce

1. In the test fixture, set `drawio@synced`'s scope to `user`.
2. Run `retire-local-plugins.sh --dry-run`.
3. It accepts drawio as an account plugin. It should refuse.

### Example scenario

A machine in an odd state is migrated on a check that did not really hold, or the run ends in a traceback.

### Notes for a fix

Filter `ids` and the local superpowers to the right scopes; normalise both paths before comparing; apply the synced-root containment `deny_plugin_connectors.py` uses; return a manifest only when it is a dict; catch `OSError` around every CLI call and the unlink; print a label per call rather than a slice.

**Source:** gemini-4-neon-high — plugins-from-account phase review pass 1, 2026-11-28. **Path:** unusual input.

---

<a id="ki-22"></a>

## KI-22 — one bad server entry in plugin.json hides the rest of the list

**Severity:** Medium
**Likelihood:** Rare
**Where:** [deny_plugin_connectors.py](../claude-setup/deny_plugin_connectors.py) — `def servers_of(plugin, folder):`

### What happens

`servers_of()` catches errors around a whole `mcpServers` value, so in a list form the first missing or malformed entry skips every entry after it, and those servers stay undenied. A synced item whose `installPath` is a non-string truthy value also escapes `inventory()`'s checks and ends in a traceback.

### Steps to reproduce

1. Give a synced plugin `"mcpServers": ["./missing.json", {"srv": {"command": "x"}}]`.
2. Run `deny-plugin-connectors.sh`.
3. It warns and denies nothing for that plugin. It should warn about `./missing.json` and still deny `plugin:<plugin>:srv`.

### Example scenario

A plugin's connector keeps failing at every start because one sibling entry was broken.

### Notes for a fix

Catch per entry inside `declared()`, still letting `Refused` through; refuse a non-string `installPath` in `inventory()`.

**Source:** gemini-4-neon-high — plugins-from-account phase review pass 1, 2026-11-28. **Path:** unusual input.

---

<a id="ki-23"></a>

## KI-23 — the cloud snippet's staging file and file join have edge cases

**Severity:** Medium
**Likelihood:** Rare
**Where:** [claude-setup/SKILL.md](../claude-setup/SKILL.md) — `# fence: cloud-standards`

### What happens

The snippet writes a fixed name, `~/.claude/.CLAUDE.md.new`: a symlink already there is followed, and two concurrent runs collide. It joins `core.md` and `claude.md` with no separator, so a `core.md` without a final newline glues the next heading onto its last line. A failing `git rev-parse` inside `printf`'s arguments does not stop the run, and writes an empty commit marker.

### Steps to reproduce

1. Create `~/.claude/.CLAUDE.md.new` as a symlink to another file.
2. Run the snippet.
3. The other file receives the standards, and `CLAUDE.md` becomes that symlink. It should write a fresh file.

### Example scenario

A setup script on a VM that already has an odd `~/.claude` writes the standards somewhere else.

### Notes for a fix

Create the staging file with `mktemp "$HOME/.claude/.CLAUDE.md.XXXXXX"` and register the trap before it; read the commit into a variable first; put a newline between the two files.

**Source:** gemini-4-neon-high — plugins-from-account phase review pass 1, 2026-11-28. **Path:** external interference.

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

<a id="ki-18"></a>

## KI-18 — the exit-1 wording and the rerun advice overstate what happened

**Severity:** Low
**Likelihood:** Rare
**Where:** [blocked-folders.sh](../claude-setup/blocked-folders.sh) — `# Exit 0 done;`

### What happens

The wrapper's header says exit 1 means nothing changed, but a record write that fails after the settings rename also exits 1, with the settings changed. The message for that case says to rerun, and step 2c says the same, though a rerun cannot record the rules just added: they stay unrecorded, so unlisting their folder later leaves them in place.

### Steps to reproduce

1. Run the suite's `a record write that fails after the settings landed says so` test: it exits 1
   with the rule in `settings.json`.
2. Compare with the header line `1 the settings file or the record is unusable (nothing changed)`.
3. Clear the obstruction and rerun: the rerun warns that matching rules are treated as yours, and
   the record stays empty for them.

### Example scenario

The record directory is briefly unwritable; the user is told to rerun and assumes all is settled.

### Notes for a fix

Word the header as step 2c does, and say in the message and step 2c that those rules stay unrecorded and must be removed by hand if their folder is unlisted.

**Source:** gpt-6.2-astra:high, gemini-4-neon-high — dev-setup 1.4.0 phase review pass 5, 2026-11-26. **Path:** happy path (the header); external interference (the rerun advice).

---

<a id="ki-19"></a>

## KI-19 — a line-break character inside a list line splits it in two

**Severity:** Low
**Likelihood:** Rare
**Where:** [blocked_folders.py](../claude-setup/blocked_folders.py) — `lines = f.read().splitlines()`

### What happens

`read_folders()` splits the list with `splitlines()`, which also breaks at a bare `\r`, form feed, vertical tab and the Unicode line separators. A path holding one is split before the control-character check, so its first part is blocked and later line numbers shift.

### Steps to reproduce

1. Write one list line holding `<folder>`, then `\x0c`, then `x`, followed by a newline.
2. Run `blocked-folders.sh`: `<folder>` is blocked and the line count is one too high. Expected: a
   warning that list line 1 holds a control character.

### Example scenario

A list edited in a tool that leaves a form feed in a path blocks the wrong folder.

### Notes for a fix

Split on `\n` only and strip one trailing `\r`, then let the control-character check see the rest.

**Source:** gemini-4-neon-high — dev-setup 1.4.0 phase review pass 5, 2026-11-26. **Path:** unusual input.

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

---

<a id="ki-20"></a>

## KI-20 — bootstrap leaves a dangling Codex link once drawio moves out of Skills

**Severity:** Low
**Likelihood:** Rare
**Where:** [bootstrap.sh](../bootstrap.sh) — `for d in "$SKILLS"/*/; do`

### What happens

drawio 2.0.0 moves the drawio folder from `Skills/` to `Plugins/`. bootstrap links each `Skills/`
folder into `CODEX_SKILLS_DIR`, so a fresh run no longer gives Codex drawio, and a link an
earlier run made now points at nothing.

### Steps to reproduce

1. Run `bootstrap.sh` with `CODEX_SKILLS_DIR` set while `Skills/drawio` exists.
2. Move `Skills/drawio` to `Plugins/drawio` and run it again.
3. `CODEX_SKILLS_DIR/drawio` dangles, and nothing reports it. Expected: Codex gets drawio from
   its plugin, and the old link is removed.

### Example scenario

No Mac sets `CODEX_SKILLS_DIR` today, so nothing dangles yet; Codex setup is where it would.

### Notes for a fix

Codex setup (programme step 7) installs drawio as a plugin through the ChatGPT app, as Claude
gets it from the claude.ai account, and removes links in `CODEX_SKILLS_DIR` whose target is gone.

**Source:** gpt-6.2-astra:high — plan review (C-08), plugins-from-account phase, 2026-11-28. **Path:** unusual input.
