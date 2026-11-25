# Phase record

**The phase in flight, and nothing else.** Written at `phase-workflow` §2 step 3, preserved across
sessions, and read back at §4 for `MERGE_METHOD`. It is overwritten at each phase start, never
appended. When no phase is in flight the body is the single line `No phase in flight.`

---

## Standards change report (companion to dev-skills 2.2.0)

| Key | Value |
| --- | --- |
| `ORIGIN_URL` | `git@github.com:rahulragunathan/dev-setup.git` |
| `ORIGIN_PUSH_URL` | `git@github.com:rahulragunathan/dev-setup.git` |
| `REPO` | `rahulragunathan/dev-setup` |
| `DEFAULT_BRANCH` | `main` |
| `PHASE_BRANCH` | `feature/standards-change-report` |
| `MERGE_METHOD` | `squash` |
| Branched from | `origin/main` at `99d11fa` |
| Started | 2026-11-23 |
| `PR` | 6 |
| Release | v1.2.0 |

`squash` is the first allowed method in the order squash, rebase, merge. The plan lives in
`~/.claude/plans/2026-11-23-helpers-fix-plan.md`; dev-skills ships 2.2.0 from
`bugfix/dependable-helpers` in the same phase.
