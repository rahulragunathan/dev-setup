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
| Release | v1.4.0 |

`squash` is the first allowed method in the order squash, rebase, merge. The plan lives in
`~/.claude/plans/2026-11-26-settings-helpers-plan.md`, its design in
`~/.claude/plans/2026-11-26-settings-helpers-design.md`.

**What landed.** KI-09, KI-10 and KI-11 fixed in claude-setup's two settings helpers, whose
Python moved into modules, with input checks; a standards rule that keeps Python longer than a
couple of lines out of shell scripts. Deviations from the plan: `install-link.sh` kept its two-line
Python, now a `python3 -I` one-liner, since the new rule allows that; the KI-09 tests plant a
`sitecustomize.py` on `PYTHONPATH`, since a script run as a file puts its own folder on the path,
not the working folder.

**The review loop.** Four external passes on an ownership-recovery protocol (pending claims,
recovery branches, record headers, a staging folder) each found new rare edge cases, and a
redesign to add-only was tried and reversed at the user's request. The user then chose to cut back
to the code before the loop (`cf99702`) less the pending claim: the settings are written before the
record, and the known limit is KI-15. KI-12 to KI-14 were filed, all Low until the triage change
re-rates them. The final pass on the whole phase pilots that triage.
