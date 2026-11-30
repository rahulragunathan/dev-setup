# Phase record

**The phase in flight, and nothing else.** Written at `phase-workflow` §2 step 3, preserved across
sessions, and read back at §4 for `MERGE_METHOD`. It is overwritten at each phase start, never
appended. When no phase is in flight the body is the single line `No phase in flight.`

---

## Pre-setup batch: run the plugins from Codex and Antigravity

| Key | Value |
| --- | --- |
| `ORIGIN_URL` | `git@github.com:rahulragunathan/dev-setup.git` |
| `ORIGIN_PUSH_URL` | `git@github.com:rahulragunathan/dev-setup.git` |
| `REPO` | `rahulragunathan/dev-setup` |
| `DEFAULT_BRANCH` | `main` |
| `PHASE_BRANCH` | `feature/pre-setup` |
| `MERGE_METHOD` | `squash` |
| Branched from | `origin/main` at `7a85f1f` |
| Started | 2026-11-29 |
| Plan | `~/.claude/plans/2026-11-29-pre-setup-plan.md` |
| `PR` | 15 |
| Release | v1.6.0 |

Companion repositories in this phase, each with its own record: `rahulragunathan/dev-skills` and
`rahulragunathan/drawio`, both on `feature/pre-setup`. This one merges last, after dev-skills.

What the phase did: ENH-19 closed with the standards rule "Keep long shell out of skills", and a
second rule added on the user's request mid-phase, "A built-in review returning does not end the
turn", in the Claude Code section. Both are pinned by `tests/standards.bats` and installed into
`~/.claude/CLAUDE.md` on this machine. After the first gate, at the user's request: two more
standards tests, and `bootstrap.sh` makes the account's noreply address the default email of every
repository with a remote on the account, since `record-reset.sh`'s commit with the private email was
refused on push.
