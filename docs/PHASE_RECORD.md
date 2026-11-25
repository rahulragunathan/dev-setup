# Phase record

**The phase in flight, and nothing else.** Written at `phase-workflow` §2 step 3, preserved across
sessions, and read back at §4 for `MERGE_METHOD`. It is overwritten at each phase start, never
appended. When no phase is in flight the body is the single line `No phase in flight.`

---

## The deep cut

| Key | Value |
| --- | --- |
| `ORIGIN_URL` | `git@github.com:rahulragunathan/dev-setup.git` |
| `ORIGIN_PUSH_URL` | `git@github.com:rahulragunathan/dev-setup.git` |
| `REPO` | `rahulragunathan/dev-setup` |
| `DEFAULT_BRANCH` | `main` |
| `PHASE_BRANCH` | `feature/deep-cut` |
| `MERGE_METHOD` | `squash` |
| Branched from | `origin/main` at `31d1d43` |
| Started | 2026-11-25 |
| `PR` | 7 |
| Release | v1.3.0 |

`squash` is the first allowed method in the order squash, rebase, merge. The plan lives in
`~/.claude/plans/2026-11-25-deep-cut-plan.md`, its design in
`~/.claude/plans/2026-11-25-deep-cut-design.md`. dev-skills ships the template fix as 2.2.2 on
its own PR first.
