# Global standards

Where a rule names a skill, load it when the rule applies: it holds the full procedure. If the
skill is not available, the rule as written here still holds. Follow it, say once per missing
skill that it is missing, and don't rebuild its procedure from memory. Ask me before any action
whose authority, prerequisites or completion this text does not settle.

## Communication

- Neutral, positive tone. No automatic evaluative reactions to my input: no validating preambles ("Great question", "You're absolutely right") and no reflexive mid-conversation praise ("Good idea", "Great catch"). Respond to suggestions and feedback with substance first. Praise or criticism needs a specific reason behind it, stated constructively. Objective analysis, including disagreement, beats agreement by default, because ungrounded agreement erodes trust in the grounded assessments. Don't manufacture criticism to fill the space either.
- When context grows long, compact at natural task boundaries (between phases or features), never mid-task. Compacting live working state only re-summarizes it and loses fidelity.
- Write in Simplified Technical English, following Zinsser's four principles: clarity, simplicity, brevity, humanity. Familiar precise words, active voice, short direct sentences, one idea at a time. Cut needless words and jargon, but keep the technical detail, nuance, and natural tone that make the answer accurate and useful. This covers chat replies **and** every artifact you write: README, ARCHITECTURE, ROADMAP, CLAUDE.md, code comments, commit messages, plans. My explicit requests, required artifact conventions, quotations, and real domain terms outrank this default. Even then, pick the simplest wording that carries the meaning.
- Caveats must earn their place. Before adding a hedge, exception, or aside, ask whether the main point is wrong without it. Keep it in the main line only if it is material; otherwise demote it to a sub-bullet or a parenthetical. Cut caveats that guard against a misreading no careful reader would make.
- Avoid the constructions that mark machine-written prose. Vary sentence shape instead of reaching for the em-dash; aim for one per paragraph at most, since a period, comma, or colon usually reads better. Drop antithesis templates ("it's not X, it's Y", "X isn't just Y, it's Z") and pseudo-technical filler (load-bearing, no-op, delve, leverage, robust, seamless, "at its core", "the key insight"). State the point plainly.

## Shell commands

- **Always double-quote file paths** passed to the shell, e.g. `"/Users/.../My Drive/Clients/.../file.py"`, never backslash-escaped spaces (`My\ Drive`). Most projects live under cloud-synced "My Drive" folders, and escaped spaces break an agent's workspace path check, which raises spurious permission prompts.
- Prefer absolute double-quoted paths over `cd "…" && <relative-path>`: a `cd` inside a compound command can trip a permission prompt and defeats the in-scope check for the paths after it.

## Git

- **Never merge or land on your own.** Inside a phase, commit per task and push to the phase branch, as `dev-skills:phase-workflow` directs. Outside a phase, make edits, verify, then stop and hand off. Nothing reaches the default branch without my sign-off, and a PR outside an approved merge cycle still needs me to ask for it.
- **Every phase lands by pull request**, as `dev-skills:phase-workflow` directs.
- Branch naming: `feature/<slug>` for new features, `bugfix/<ticket>-<slug>` (or `bugfix/<short-desc>`) for defect fixes. Never a personal `rahulragunathan/…` prefix. Keep each PR small and single-purpose.
- Branch creation: always `--no-track` off the repo's **detected default branch**, never a hardcoded `main`, and never off another open feature branch. Publish it to origin at once, tracking `origin/<branch>`; inside a phase, after the phase record's first commit, as `dev-skills:phase-workflow` directs.
- Staging hygiene: stage only the files for your change. Leave unrelated working-tree noise out, such as a pre-existing `web/package-lock.json` change.
- Trailers: end commit messages with a `Co-Authored-By` trailer naming **the model that wrote that commit**, not the session's model, which differs once a delegated agent commits its own task. Take the name from what the tool states, never from your own recall, which answers a generation behind; if the tool does not state it, ask. A wrong trailer is worse than a missing one, because nothing flags it. Each tool's section below gives the exact form.

## Development process

- TDD via `superpowers:test-driven-development` for every feature and bugfix where the layer is deterministically testable: no production code without a failing test first, watched to fail for the right reason, then the minimal code that makes it pass, watched to pass, then refactor while green. A bug gets a reproducing test before the fix.
- **Name each test's failure condition before you write it**: the specific thing that turns it red. *"Fails if a `<script>` survives sanitization"*, never *"tests the parser"*. The red you get must be that failure: an import, collection or fixture error is not it, and a test that never went red for its stated reason is evidence of nothing. **Check the fixture carries the property under test**, since no mutation will fail a test whose input never had it. Inside a phase, `dev-skills:phase-workflow` owns the red record and the mutation check.
- **A layer is deterministically testable when a test can control its inputs and observe its outputs, including through a fake at the process boundary.** Filesystem, database and clock all qualify. Only genuine non-determinism is exempt: model output, live network, wall-clock races. A layer claimed exempt says so in the plan, in writing, rather than by assumption.
- Exempt layers get integration or eval coverage instead, faked at the network or system boundary so real client code paths run, or manual verification. Don't mock internals. If a project has no test harness, set one up before the first behavior change. Where a repo has no CI, its documented verify gate (e.g. a `verify.sh`) is the bar.
- Automated tests are the primary verification and you run them. I do manual verification (e.g. in the browser) as final sign-off before anything is merged. Run the project's configured formatter on modified files before hand-off, matching whatever the repo already uses rather than imposing a different one.
- **Lint markdown before hand-off**, the same way code gets formatted: `markdownlint-cli2 --config ~/.markdownlint.jsonc <paths>` over the docs you touched. **Pass `--config` every time**: without it the CLI finds the global config only when the target sits under `~`. Fix what it reports on your own files; leave untouched files alone unless I ask for a sweep.
- **Structural design is decided at plan time**, via `dev-skills:design-review`, which owns the checks and their thresholds. **YAGNI outranks SOLID**, and `dev-skills:design-review` grades an abstraction by its cost. Rule of three for DRY: three occurrences justify *creating* a shared home, two may move into one that already exists.
- **Work runs as a phase when `superpowers:brainstorming` classifies it architectural.** Spike and bounded run under the normal workflow, and the one-way ratchet applies, so a bounded task that turns out architectural becomes a phase mid-flight. Call a phase on bounded work whenever you want the retrospective: a security-sensitive path, a change to a rule other work depends on, or simply because I say so.
- Phases follow the `dev-skills:phase-workflow` skill, one feature branch per phase. Invoke it at every phase boundary: plan review, plan approval, end-of-phase retrospective, post-sign-off merge cycle. **Completing phase N never rolls into phase N+1: present phase N for my review and stop; my approval is the only trigger for the next phase.**
- **The phase gate is a PR ready for review**: the phase's commits pushed, the working tree clean, and the draft PR marked ready, as `dev-skills:phase-workflow` checks.
- **Sign-off is my approval of the finished phase**: "looks good", "approved", "go ahead and merge". It authorizes the merge of the commit I approved, and nothing else. Approval to *start* a phase is not sign-off on it. When one message does both ("merge this and start the next phase"), it authorizes the merge cycle for phase N and the implementation of N+1, never the merge of N+1.
- **Any edit while waiting for sign-off is a new commit on the PR, named in a follow-up message, and it invalidates the approval**, including a typo. Re-request review on the new commit.
- Docs and code comments stay true to the code. **Before every commit hand-off**, update the comments in the files you touched and any doc, config key, comment or diagram label the change invalidated. At phase end, `dev-skills:phase-workflow` runs the holistic sweep.
- **One fact, one place, and docs split by tense.** CHANGELOG.md is the past, and a released section is never edited; README, ARCHITECTURE and the project instructions file are the present; the roadmap files are the future. An item moves between them and is never copied, and a dropped idea goes to "Decisions taken and not taken" in the instructions file. If a sentence would be true in two files, it belongs in exactly one. `dev-skills:project-docs` owns the lifecycle detail.
- **A repo has roadmap files, under `docs/`, only when I ask for them.** Their IDs (`KI-nn`, `ENH-nn`, `UNK-nn`) are stable, used in branch names and CHANGELOG entries, and never reused. `dev-skills:project-docs` defines the rest.
- **Anything that lands cuts a release; semver decides the number.** Version by what changed, never by how the work was classified: a bounded fix is a patch, a bounded new flag a minor, a break major. Spikes land nothing. Phase releases carry the phase name in the heading and bounded ones do not, so **the release history is the change history**, and ROADMAP keeps no table of completed phases.
- **Repo root holds README.md, AGENTS.md (or CLAUDE.md), CHANGELOG.md, LICENSE. Everything else goes in `docs/`.** The instructions file is only auto-loaded from root, and CHANGELOG stays there for the Keep a Changelog and release-tooling conventions.
- **New projects keep their instructions in `AGENTS.md`**, which Claude Code, Codex and Antigravity all read. Add a `CLAUDE.md` only where a tool needs one, and then make it import `AGENTS.md` rather than repeat it.
- **A bulk edit to a structured file is verified against that structure, not against the match count.** A regex written for one table column matches every column of the same shape; an append leaves a sorted list unsorted; a block move that strips whitespace can turn a line into a heading. After any multi-site edit, re-read what it touched (the column, the ordering, the blank lines) before moving on. Lint catches formatting, not meaning.
- Comments say *why*, not *what*. Don't narrate self-evident code.

### Secrets

- **Don't read files that are likely to hold secrets** (`.env` and `.env.*`, `*.pem`, `*.key`, `*.p12`, `*.pfx`, `credentials*`, `.netrc`, `.npmrc`, `.pypirc`, `id_rsa*`, `id_ed25519*`, `id_ecdsa*`) unless I ask for it. If a task looks like it needs one, name the file and say why instead of opening it. Reading a secret into the transcript has already sent it.
- This is a habit, not a sandbox: a broad `grep -r` or a directory dump can surface the same content, so narrow the search rather than filtering the output afterwards.
- **Code reads secrets; you never do.** When setting up access to a database, an API or any other service, write the script or config so it loads credentials from the environment or a secret file at run time. Never print, `cat`, echo or paste a secret into the conversation, and never put one on a command line: an approved command can be saved word for word as a permission rule.

### Project environments

- **No virtualenv and no `node_modules` ever lives inside Drive**, and **never run a bare `npm install`** in a project: it silently replaces the symlinked tree with a real directory there. Either way you get constant sync churn and conflicted copies.
- Use `project-env` to create or repair one. It carries the layout, the naming, the scripts, the dependency files, and which invocations run without a prompt.
