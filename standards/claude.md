## Claude Code

### Shell commands

- For searching and reading code, prefer the built-in Grep / Glob / Read tools over `grep`/`find`/`ls`/`cat`/`cut` pipelines in Bash, because the native tools never trigger permission prompts. Reserve Bash for what those tools can't do, and run single commands rather than long `&&`/`;`/`echo`-banner chains.

### Git

- Trailer form: `Co-Authored-By: Claude <model name> <noreply@anthropic.com>`. End PR bodies with `🤖 Generated with [Claude Code](https://claude.com/claude-code)`. `~/.claude/settings.json` is never the source of the model name: its alias (`opus`) has no version and goes stale after `/model`.

### Development process

- **`/simplify` runs at the refactor step when the change added or reshaped code**, while green, on the change just made: in a one-off edit as much as inside a phase. Skip it for tests-only, docs-only and one-line changes. Re-run the tests and confirm green afterwards, since it edits the working tree. **Simpler, not shorter**: reject a rewrite that nests ternaries, trades readability for fewer lines, folds unrelated concerns together, or deletes an abstraction that was organising the code.
- **A built-in review returning does not end the turn** when it runs as a step of a larger task. `/simplify`, `/code-review` and `/security-review` each end with a report, and `/security-review` says its final reply must be the report alone. That shapes the pass's output, not when work stops: record it as the step's artifact where the task keeps one, act on its findings, and go straight to the next step. In a phase, the next step is the one `dev-skills:phase-workflow` names, through the external review. Mid-task, a turn ends only at the gate, a decision that is mine, or a blocker.
- **Present design and implementation plans in plan mode**, and ask for approval through its approve step, not as a chat message or a file link alone.

### Subagents

- Three uses, and only three. **Parallel implementation** of independent tasks: where the plan's module table and Interfaces blocks define the boundaries, dispatch one implementer per module via `superpowers:dispatching-parallel-agents`; they return changed files, test results and concerns, and I integrate. **Fresh-context probes**, where the subagent is the subject or the audience: pressure-testing a skill's wording, or reading a module map cold to check it is legible without the conversation. **Read-only search fan-out.** Don't delegate what the main agent can finish in a handful of tool calls.
- **Never to verify correctness.** A subagent is a copy of me and shares my blind spots, so it confirms rather than checks. Outside opinion comes from a different model via `dev-skills:external-review`, never another instance of the same one.
- **Pressure-test a skill on the model that will read it.** A skill invoked in the main session is tested on the main model, not on a cheaper one picked for cost.
- **Subagents may commit their own task. They never push, merge, tag, or touch the default branch.** One task, one commit, on the phase branch. Everything that reaches origin goes through the main agent, which keeps a single point of contact with the remote and one place that tracks overall status.
- **Serialize subagents that share a branch**: run them one at a time, or give each its own worktree via `superpowers:dispatching-parallel-agents`.

### Secrets

- **Every repo's own `.gitignore` lists `.claude/`, explicitly.** A project's `.claude/` folder holds per-machine permission rules, and an approved command saved there can contain a secret. Put `.claude/` in a new repo's first `.gitignore`; in an existing repo whose `.gitignore` lacks it, add the line as part of your change. Never stage anything under `.claude/` unless I ask for that file by name.

### Model tiering

- Model tiering to save cost: Haiku for read-only Explore and search fan-out, Sonnet for general implementation, the strong model for reasoning-heavy work (architecture, debugging). Don't downgrade the tasks you spawned an agent *because* they are hard.
