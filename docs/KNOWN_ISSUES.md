# Known Issues

Open defects, most severe first. [ROADMAP.md](ROADMAP.md) carries the one-line index; this
file carries enough detail to pick an item up without digging.

Each entry has a stable ID — use it in branch names (`bugfix/ki-02-<slug>`) and in the
CHANGELOG entry that closes it. How an entry enters and closes is in [ROADMAP.md](ROADMAP.md).

`roadmap.py check` reads these levels, Severity, Likelihood, Path and Area below, in row order,
from the template bundled with `project-docs`. In a project's own copy the tables are for
reading: editing them changes nothing. Severity and Likelihood are required, and ROADMAP mirrors
them. Path and Area are optional for now; check validates them when present, and ROADMAP does not
mirror them.

**Steps To Reproduce** say how to make the defect happen, from a clean start. **Example
Scenario** says why it matters, in the project's own terms.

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
| **Almost Always** | Anyone following the documented workflow hits it. |
| **Likely** | Hit whenever a common condition holds — a second machine, an overlapping run, a particular option. |
| **Rare** | Needs an unusual trigger, or only bites in combination with another failure. |

**Judge the harm, not the code path.** A wrong value computed on every run is `Rare` when it only
misleads after something else has already failed, and **a defect that is always present but
harmful only in combination is `Rare`**. Conversely, if a documented step is what triggers it,
that is `Almost Always` for everyone who follows the step, however unusual it looks from outside.

**Rate both, because one number cannot carry both.** `Rare · Critical` and `Almost Always · Low`
are opposite kinds of work — the first is a landmine, the second is friction — and a single
rating hides which you are looking at. Both still get fixed.

## Path

| Level | Means |
| ------- | ------- |
| **Happy Path** | The documented workflow, run normally, with ordinary inputs. |
| **Unusual Input** | Odd but legal data: strange names, exotic formats, a rarely used option. |
| **External Interference** | Another process or user writing the same files, a crash or kill mid-run, a hostile local writer, a filesystem quirk. |

## Area

| Level | Means |
| ------- | ------- |
| **Code** | The defect is in code that runs. |
| **Docs** | The defect is in prose: a skill, a README, a comment. |
| **Tests** | The defect is in a test or its fixture. |

**Path is what kind of use reaches the defect; Area is what kind of file holds it.** A README step
that breaks the workflow is `Docs` on the `Happy Path`.

**A grouped entry** holds deferred findings that do not get an entry of their own (see
`external-review`, "Filing deferred known issues") and that share one unit and one kind of
defect. Its title names both (`Edge cases in install-link.sh`). It is rated by its most severe
member, and its **Where** cites the unit. Each section lists the members, one bullet or step
each, and each member keeps its own Source. When a member is fixed, remove it from the list;
close the entry when none is left.

---

<a id="ki-27"></a>

## KI-27 — install-standards.sh and install-link.sh can lose an atomic replace

**Severity:** High
**Likelihood:** Rare
**Path:** External Interference
**Area:** Code
**Where:** [install-standards.sh](../install-standards.sh) — `mv "$BACKUP_TMP" "$BACKUP" && mv "$TMP" "$TARGET"`

### What Happens

A grouped entry: the two installers' replace steps.

- `install-standards.sh` builds the new file in `$TMPDIR` and moves it onto the target. Across
  filesystems `mv` copies rather than renames, so a crash mid-copy leaves a partial
  `CLAUDE.md`. Source: gpt-6.2-sol:high (sol-12), gemini-4-neon-high (neon-c2-1). This was
  KI-05.
- A folder that appears mid-run, or a second writer between the final check and the move, can
  be overwritten. Source: gpt-6.2-sol:high (sol-11, sol-14), gemini-4-neon-high (neon-c2-4).
  This was KI-07.
- `install-link.sh` has the same window between its checks and its moves, and no `--` before
  its paths. Source: gemini-4-neon-high (neon-c2-9).

### Steps To Reproduce

1. Set `TMPDIR` to a folder on another volume, such as a mounted disk image.
2. Run `install-standards.sh` and stop it during the final `mv`.
3. The target holds part of the new file.

### Example Scenario

Nobody here sets `TMPDIR` to another volume, so this needs a deliberate setup to hit.

### Notes For A Fix

Make the temporary file beside the target, so the final `mv` is a rename on one filesystem.

**Source:** gpt-6.2-sol:high, gemini-4-neon-high — repo review, roadmap reset 2026-11-29.

---

<a id="ki-28"></a>

## KI-28 — Edge cases in the settings helpers

**Severity:** High
**Likelihood:** Rare
**Path:** Unusual Input
**Area:** Code
**Where:** [blocked_folders.py](../claude-setup/blocked_folders.py) — `def publish(target, snapshot, data, state_path, record):`

### What Happens

A grouped entry: `blocked_folders.py` and `deny_plugin_connectors.py`, which edit
`settings.json`.

- A `settings.json` that parses but that Claude Code rejects, such as one with a duplicate key,
  is validated and written back. Source: gpt-6.2-sol:high (sol-15). This was KI-12 to KI-14.
- Alternate settings files share one ownership record, and a stale record can remove a rule
  the user later wrote by hand. Source: gpt-6.2-sol:high (sol-16, sol-17). A run that stops
  between its two writes, followed by a hand-written copy of an old rule, can lose that copy.
  This was KI-15.
- Some paths, such as a FIFO, can hang the readers, and a file that disappears mid-run aborts
  rather than retries. Source: gpt-6.2-sol:high (sol-20), gemini-4-neon-high (neon-c1-11).

### Steps To Reproduce

1. In a fixture, give `settings.json` two `"permissions"` keys.
2. Run `blocked-folders.sh`: it accepts the file and writes it back with one of them.

### Example Scenario

A hand edit leaves a duplicate key; the helper silently keeps the last one, and the rules under
the first are gone.

### Notes For A Fix

Refuse duplicate keys with `object_pairs_hook`, and open only regular files. The ownership
design is a recorded decision in AGENTS.md; change it only with the user.

**Source:** gpt-6.2-sol:high, gemini-4-neon-high — repo review, roadmap reset 2026-11-29.

---

<a id="ki-29"></a>

## KI-29 — The private-folder list can be split or misread

**Severity:** High
**Likelihood:** Rare
**Path:** Unusual Input
**Area:** Code
**Where:** [blocked_folders.py](../claude-setup/blocked_folders.py) — `def read_folders(list_path):`

### What Happens

A grouped entry: reading `~/.config/dev-setup/blocked-folders`.

- `read_folders()` splits with `splitlines()`, which also breaks at `\x0b`, `\x0c`, `\x1c` to
  `\x1e` and other separators, before it checks for control characters, so one line can become
  two paths. Source: gpt-6.2-sol:high (sol-18), gemini-4-neon-high (neon-c1-7). This was KI-19.
- A rejected line can drop the protection an earlier run gave its folder, and a non-regular file
  at the list's path is misclassified. Source: gpt-6.2-sol:high (sol-18), gemini-4-neon-high
  (neon-c1-4).

### Steps To Reproduce

1. In a fixture, write a list line holding a form feed in the middle of a path.
2. Run `blocked-folders.sh`: it writes rules for two paths, neither of them the folder meant.

### Example Scenario

A path pasted from a document with a stray control character stops being blocked, and the
output names a line rather than the folder, so it is easy to miss.

### Notes For A Fix

Split on `\n` only, and reject a line holding any other control character, as the script
already does for the ones it checks.

**Source:** gpt-6.2-sol:high, gemini-4-neon-high — repo review, roadmap reset 2026-11-29.

---

<a id="ki-30"></a>

## KI-30 — Edge cases in the plugin helpers and the cloud setup snippet

**Severity:** High
**Likelihood:** Rare
**Path:** Unusual Input
**Area:** Code
**Where:** [deny_plugin_connectors.py](../claude-setup/deny_plugin_connectors.py) — `def servers_of(plugin, folder):`

### What Happens

A grouped entry.

- Connector discovery misses some valid declarations, such as server keys outside the wrapper
  or a partial manifest list, and still reports success, so a connector stays allowed. Source:
  gpt-6.2-sol:high (sol-22), gemini-4-neon-high (neon-c1-12). This was KI-21.
- Drift in `claude plugin list --json` can skip a plugin silently or crash a helper with a
  traceback. Source: gpt-6.2-sol:high (sol-23), gemini-4-neon-high (neon-c1-14). This was
  KI-22.
- Retirement can remove a user-installed plugin outside the migration set when names collide.
  Source: gpt-6.2-sol:high (sol-25), gemini-4-neon-high (neon-c1-13).
- The cloud snippet stages at a fixed `~/.claude/.CLAUDE.md.new`. Source: gpt-6.2-sol:high
  (sol-29), gemini-4-neon-high (neon-c1-2). This was KI-23.
- The shell rule's cloud example gives "before any repository is there" as the reason, where the
  reason is that the dev-setup checkout is not there yet. Source: gpt-6.2-sol:high (pre-setup pass 3).

### Steps To Reproduce

1. In a fixture, give a synced plugin a `.mcp.json` with a server outside `mcpServers` beside
   a valid one.
2. Run `deny-plugin-connectors.sh`: it denies one server and reports success.

### Example Scenario

A plugin update adds a second connector in a shape the helper does not read, and that connector
loads on this Mac although every connector of that plugin was meant to be denied.

### Notes For A Fix

Fail loudly on a shape the helper does not recognise rather than skip it. Stage the snippet's
output with `mktemp` in `~/.claude`.

**Source:** gpt-6.2-sol:high, gemini-4-neon-high — repo review, roadmap reset 2026-11-29.

---

<a id="ki-34"></a>

## KI-34 — The cloud setup snippet runs the hooks of any repo that is cloned

**Severity:** High
**Likelihood:** Rare
**Path:** External Interference
**Area:** Code
**Where:** [SKILL.md](../claude-setup/SKILL.md) — `git config --global core.hooksPath .githooks`

### What Happens

The setting is global and the path is relative, so Git looks for `.githooks/` inside whatever
repository it is working on. A cloned repo that ships `.githooks/post-checkout` gets it run during
the clone, before anyone has read it. Git normally never runs hooks that come with a clone. The
README's per-clone setting is not affected.

### Steps To Reproduce

Run on 2026-12-22 with a throwaway home folder:

1. Run `git config --global core.hooksPath .githooks`.
2. Clone a repository whose `.githooks/post-checkout` is executable and writes a file.
3. Observed: the file is there as soon as the clone ends.

### Example Scenario

In a cloud session you ask Claude to look at someone's repository. Cloning it runs their code in the
VM, with whatever access that session has, including to your GitHub repos.

### Notes For A Fix

Install a `pre-commit` that runs gitleaks in a fixed folder outside any repository, and set
`core.hooksPath` to that absolute path. Update the check in step 4b and `cloud-gitleaks.bats`.
Each cloud environment needs the new script pasted in. Until then, removing the
`git config --global` line closes the hole; the `gitleaks` workflow still scans each push.

**Source:** claude-opus-5-6 — security review of the whole repo, 2026-12-22.

---

<a id="ki-35"></a>

## KI-35 — The gitleaks hook and workflow pass some committed secrets

**Severity:** High
**Likelihood:** Rare
**Path:** Unusual Input
**Area:** Code
**Where:** [pre-commit](../.githooks/pre-commit) — `exec gitleaks git --pre-commit --staged --redact --no-banner`, [gitleaks.yml](../.github/workflows/gitleaks.yml) — `git --redact --no-banner --verbose`

### What Happens

Both read Git's text diff, so anything Git does not print as text is never scanned, and the scan
reports no leaks. Every repo that uses the shared workflow or a copy of the hook is affected.

- **Both pass:** a file marked `-diff` or `binary` in `.gitattributes`, a file with a NUL byte, and a
  UTF-16 file.
- **The hook passes** with `color.diff=always` in the Git config.
- **The workflow passes** a secret that was added only in a merge commit. The hook blocks that one.

### Steps To Reproduce

Run on 2026-12-22 with gitleaks 8.30.1 and a made-up GitHub token:

1. Commit the token in a plain text file. Observed: the hook blocks it and the scan fails, as they
   should.
2. Repeat for each case above. Observed: "no leaks found".

### Example Scenario

A notebook is marked `binary` to keep diffs short, and one cell holds an API key. A private repo has
no GitHub secret scanning behind this, so nothing reports it.

### Notes For A Fix

In the workflow, add `--log-opts="--all --full-history --text -m"`. That caught the `-diff` case; the
others were not retried with it, and `--text` cannot help with UTF-16. In the hook, scan the
staged files themselves instead of the diff. Copies of the hook in other repos need the same
change.

**Source:** claude-opus-5-6 — security review of the whole repo, 2026-12-22.

---

<a id="ki-31"></a>

## KI-31 — Edge cases in bootstrap.sh's environment

**Severity:** Medium
**Likelihood:** Rare
**Path:** Unusual Input
**Area:** Code
**Where:** [bootstrap.sh](../bootstrap.sh) — `[ -e "$HOME/.markdownlint.jsonc" ] || cp`

### What Happens

A grouped entry.

- An inherited `CDPATH` can send the relative `cd` calls in `bootstrap.sh` and `install-link.sh`
  to the wrong folder. Source: gpt-6.2-sol:high (sol-6), gemini-4-neon-high (neon-c1-9,
  neon-c2-7).
- A dangling `~/.markdownlint.jsonc` symlink fails `[ -e ]`, so `cp` writes through it to
  wherever it points. Source: gpt-6.2-sol:high (sol-8), gemini-4-neon-high (neon-c1-8).
- A missing or pre-v2 `osv-scanner` is reported, but bootstrap still exits 0. Source:
  gpt-6.2-sol:high (sol-2, sol-3), gemini-4-neon-high (neon-c1-10). This was KI-06.

### Steps To Reproduce

1. In a fixture `HOME`, make `~/.markdownlint.jsonc` a symlink to a path that does not exist.
2. Run `bootstrap.sh`: the lint config is written at the link's target.

### Example Scenario

A link left from an older setup points into another folder, and bootstrap writes the lint config
there.

### Notes For A Fix

`unset CDPATH` at the top of both scripts; test `[ -e ] || [ -L ]` before `cp`; exit non-zero
when the scanner is unusable.

**Source:** gpt-6.2-sol:high, gemini-4-neon-high — repo review, roadmap reset 2026-11-29.

---

<a id="ki-32"></a>

## KI-32 — install-standards.sh keeps Python inside the shell script

**Severity:** Low
**Likelihood:** Almost Always
**Path:** Happy Path
**Area:** Code
**Where:** [install-standards.sh](../install-standards.sh) — `STAGE="$(python3 -I -c '`

### What Happens

The standards say to keep logic longer than a couple of lines in a Python module beside the
script. `install-standards.sh` runs a `python3 -I -c` block and a heredoc, so that code is out
of reach of linters and unit tests. Source: gpt-6.2-sol:high (sol-38), gemini-4-neon-high
(neon-c2-11).

### Steps To Reproduce

1. Read `install-standards.sh`: the `STAGE=` block and the `PYCODE` heredoc hold the Python.

### Example Scenario

A change to the merge logic can be tested only through the shell script.

### Notes For A Fix

Move both blocks to `install_standards.py`, run as `python3 -I`, as the claude-setup helpers do.

**Source:** gpt-6.2-sol:high, gemini-4-neon-high — repo review, roadmap reset 2026-11-29.

---

<a id="ki-33"></a>

## KI-33 — Gaps in the dev-setup test suites

**Severity:** Low
**Likelihood:** Likely
**Path:** Happy Path
**Area:** Tests
**Where:** [install-standards.bats](../tests/install-standards.bats) — `unreadable adopted input refuses without appending standards`

### What Happens

A grouped entry: tests that pass with the behaviour they name removed, and gaps.

- "unreadable adopted input refuses without appending standards" stays green with its check
  deleted. Source: gemini-4-neon-high (neon-c2-2).
- Two `install-link.bats` tests and two `blocked-folders.bats` tests do not fail when their
  behaviour is reverted. Source: gemini-4-neon-high (neon-c2-8, neon-c1-19).
- Fixtures can inherit state that defeats their isolation, the `-I` coverage misses some
  Python, and the environment setup is duplicated across suites. Source: gpt-6.2-sol:high
  (sol-40, sol-41), gemini-4-neon-high (neon-c2-12, neon-c2-14). This was KI-08 and KI-24.

### Steps To Reproduce

1. Delete the unreadable-input check from `install-standards.sh`.
2. Run `bats tests/install-standards.bats`: the test named above still passes.

### Example Scenario

A regression in the adopt path ships with a green suite.

### Notes For A Fix

Assert on the state each test names, not on a proxy, and share one fixture helper.

**Source:** gpt-6.2-sol:high, gemini-4-neon-high — repo review, roadmap reset 2026-11-29.
