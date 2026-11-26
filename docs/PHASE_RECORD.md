# Phase record

**The phase in flight, and nothing else.** Written at `phase-workflow` §2 step 3, preserved across
sessions, and read back at §4 for `MERGE_METHOD`. It is overwritten at each phase start, never
appended. When no phase is in flight the body is the single line `No phase in flight.`

---

## Safe settings helpers

| Key | Value |
| --- | --- |
| `ORIGIN_URL` | `git@github.com:rahulragunathan/dev-setup.git` |
| `ORIGIN_PUSH_URL` | `git@github.com:rahulragunathan/dev-setup.git` |
| `REPO` | `rahulragunathan/dev-setup` |
| `DEFAULT_BRANCH` | `main` |
| `PHASE_BRANCH` | `bugfix/ki-11-settings-helpers` |
| `MERGE_METHOD` | `squash` |
| Branched from | `origin/main` at `1b698fd` |
| Started | 2026-11-26 |
| `PR` | 8 |
| Release | v2.0.0 |

`squash` is the first allowed method in the order squash, rebase, merge. The plan lives in
`~/.claude/plans/2026-11-26-settings-helpers-plan.md`, its design in
`~/.claude/plans/2026-11-26-settings-helpers-design.md`.

**What landed.** KI-09, KI-10 and KI-11 fixed in claude-setup's two settings helpers, whose
Python moved into modules, with the input checks the plan review asked for; a standards rule that
keeps Python longer than a couple of lines out of shell scripts; KI-12 filed. Deviations from the
plan: `install-link.sh` kept its two-line Python, now a `python3 -I` one-liner, since the new rule
allows that; the KI-09 tests plant a `sitecustomize.py` on `PYTHONPATH`, which every call site
would import without `-I`, since a script run as a file puts its own folder on the path, not the
working folder; and both helpers now clear the temp files a stopped run left. The phase review's
first pass reworked the pending claim (before and after hashes and the staged file's identity),
the per-copy reconcile, the sidecar names and the input checks; KI-12 was narrowed and KI-13 filed.
The second pass cut recovery back to proof only (the very file staged, or the very file read),
narrowed claims on every read, bound the record to its settings file, and moved to one lock per
folder; KI-12 and KI-13 were re-rated High. The third pass still found new ways for that
ownership tracking to remove a user's rule, so on the user's choice `blocked-folders` stopped
removing rules at all: it only adds them and counts leftovers. That drop of behaviour makes the
release 2.0.0. The pending claim, recovery and record header went with it.
