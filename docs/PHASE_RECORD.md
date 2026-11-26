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
| `PR` | — |
| Release | v1.4.0 |

`squash` is the first allowed method in the order squash, rebase, merge. The plan lives in
`~/.claude/plans/2026-11-26-settings-helpers-plan.md`, its design in
`~/.claude/plans/2026-11-26-settings-helpers-design.md`.

**Scope.** KI-09, KI-10 and KI-11 in claude-setup's two settings helpers, whose Python moves into
modules, as does `install-link.sh`'s; and a new standards rule that keeps Python longer than a
couple of lines out of shell scripts.
