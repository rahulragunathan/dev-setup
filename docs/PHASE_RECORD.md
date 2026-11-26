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
`~/.claude/plans/2026-11-25-deep-cut-design.md`. dev-skills shipped the template fix as 2.2.2 on
its own PR first (merged, tag `v2.2.2`).

**What landed.** The cut, the standards tests, `AGENTS.md`, claude-setup's single no-print rule
and the 1.3.0 release docs, with ENH-12 closed. Deviations from the design: the installed text is
about 2,600 words against the revised 1,600–2,000 estimate, because more rules stayed whole after
the plan review and the phase review; the code review filed ENH-15 (step 6a), and pass 1 of the
phase review filed KI-09, KI-10, KI-11 and UNK-06; pass 2 settled UNK-06 from Anthropic's
docs and rated KI-11 Critical and KI-05 High. Pass 3's nine findings were fixed before pass 4.

**This repo's own exposure to the `AGENTS.md` rule**, checked 2026-11-26: no `CLAUDE.md`,
`.claude/CLAUDE.md` or `CLAUDE.local.md` sits in the worktree, the Drive checkout or any folder
above either. The only match is the user file `~/.claude/CLAUDE.md`, which does not count, so
under its default setting Claude Code reads this repo's `AGENTS.md` and no importer is needed.
