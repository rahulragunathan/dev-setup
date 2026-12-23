# Changelog

All notable changes to `dev-setup` are recorded here.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project
follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html). Before 1.0.0 this repo had no
releases. The `claude-setup` skill's history up to its v3.1.0 is in the archived `claude-setup`
repo.

## [Unreleased]

## [1.12.1] - 2026-12-22

### Changed

- KI-34 and KI-35 filed from a security review of the whole repo: the cloud setup snippet runs the
  hooks of any repo that is cloned, and gitleaks passes secrets in files Git treats as binary.
- The README and `claude-setup` name both gaps, and no longer overstate what deny rules cover or
  how private the folder list is.

## [1.12.0] - 2026-12-22

### Added

- **Each release gets a page on GitHub**, made from its CHANGELOG section by the tagging workflow,
  here and in every repo that calls it. Wrapped lines are joined, because a release page shows
  each line break, and relative links point at the tagged files.
- The standards say that GitHub tags and publishes releases, and that a repo with a CHANGELOG
  carries the workflow.

## [1.11.0] - 2026-12-22

### Added

- **Other repos can use the tagging and gitleaks workflows.** A repo adds a short file that calls
  `tag-release.yml` or `gitleaks.yml` here, so a fix or a new gitleaks version is made once.
  README, "New GitHub repo", has both files.
- `.githooks/pre-commit`, the master copy of the hook that scans staged changes with gitleaks,
  with its tests.

## [1.10.1] - 2026-12-22

### Fixed

- The session hook finds `repo-policies.sh` when it runs through the links in `~/.claude/skills`.
  It looked beside the link instead of beside the real folder, so it never reported anything.

## [1.10.0] - 2026-12-22

### Added

- **A session hook checks the current repo against the GitHub policies.** `repo-policy-hook.sh`
  runs `repo-policies.sh --check` in the background when a session opens in one of the user's own
  repos. Claude mentions a difference in its next response and offers the fix. A repo that
  matches is checked again after a week. `/claude-setup` step 2 installs it, and
  `claude-setup/tests/repo-policy-hook.bats` covers it.

### Changed

- `repo-policies.sh --check` reads GitHub's answers together instead of one at a time.
- `repo-policies.sh` refuses an archived repo, whose settings cannot change.

## [1.9.0] - 2026-12-22

### Added

- **`repo-policies.sh` applies the GitHub policies to one repo.** A personal account has no
  defaults for merge methods, branch deletion or branch protection, so each new repo had to be
  set by hand. It is safe to rerun and keeps the checks a repo requires. `--check` lists what
  differs and changes nothing.
  `tests/repo-policies.bats` covers it.

## [1.8.0] - 2026-12-22

### Added

- **GitHub tags each release when its PR merges.** A cloud session cannot push a tag, so
  `.github/workflows/tag-release.yml` runs `.github/tag-release.sh` when `CHANGELOG.md` changes
  on `main`. It tags the commit with the newest version and leaves an existing tag alone.
  `tests/tag-release.bats` covers it.

## [1.7.0] - 2026-12-22

### Added

- **The cloud setup script installs gitleaks and turns on each repo's `.githooks/`.** Git does
  not copy a hook setting into a fresh clone, so a cloud session committed unscanned, and a
  secret was caught only after the push. If the install fails, the script warns and leaves the
  hook off, so it never blocks a session or its commits. `tests/cloud-gitleaks.bats` covers it.
  Paste the new script from step 4b into each cloud environment to pick it up.

### Fixed

- Step 4b said a cloud environment's cache lasts about seven days. It is about two.

## [1.6.0] - 2026-11-30 — pre-setup

### Added

- **`ENH-19`: the standards keep long shell out of skills.** A shell block in a skill or doc
  past about 15 lines, or with control flow, goes in a script beside the skill or doc, called
  with flags, and no step relies on shell state an earlier call set. A snippet that runs before
  its script can be reached, such as the cloud setup snippet, stays inline, and the rule says why. It lands with dev-skills 2.6.0, which moved its long blocks
  into scripts. `tests/standards.bats` pins it.
- **A built-in review returning does not end the turn.** The Claude Code section says that the
  report `/simplify`, `/code-review` or `/security-review` ends with shapes the pass's output, not
  when work stops: inside a larger task, the next step starts in the same turn. Three times in
  one phase, a turn ended after one of them returned. `tests/standards.bats` pins it.

## [1.5.5] - 2026-11-29

### Added

- **`ENH-19`** filed: state in the standards that a long shell block in a skill goes in a script
  beside it, the counterpart of the rule for Python, to land with dev-skills `ENH-48`.

## [1.5.4] - 2026-11-29

### Fixed

- **`KI-26`: step 2b told the agent to edit `~/.claude.json` with `jq`.** That file holds account
  tokens: a bare `jq` prints it into the transcript, and `jq … > ~/.claude.json` empties it.
  The new `set-auto-updates.sh` sets `"autoUpdates": true` and nothing else, replaces the file
  atomically, keeps it private, and prints only its result. Step 2b calls it.

## [1.5.3] - 2026-11-29

### Fixed

- **`KI-25`: step 4 refused once the account sync kept an older copy.** The sync leaves an older
  release's folder beside the new one, so `retire-local-plugins.sh` found two copies of
  `dev-skills` and stopped. It now takes the copy `claude plugin list` names by its install
  path, and when a local install hides that path it skips the folders the sync lists as stale
  in its `manifest.json`.
- The retirement summary no longer cuts each call off after `--scope`.

### Changed

- README says the repository is a personal setup, public so cloud sessions can read it, and not
  meant for reuse.

## [1.5.2] - 2026-11-29

### Fixed

- **A missing private-folder list was reported as "no folders are blocked"**, though the deny
  rules from an earlier run stay in place. `blocked_folders.py` now says the earlier rules are
  kept, and step 2c tells the two cases apart, as step 6 already did. This was `KI-03`.
- **README's new-machine steps left out what `bootstrap.sh` needs first**: Homebrew, `python3`
  and the Claude Code CLI. They are listed before step 1.
- **REFERENCE.md said `rm -rf` on home and absolute paths is denied outright.** The deny rules
  match only `/` and `~` themselves; other paths are prompted, never denied. It now says so.
- **REFERENCE.md's facts about approvals and reloads were out of date.** "Always allow" clicks
  are saved in the project's `.claude/settings.local.json`, not `~/.claude.json`, and a full
  restart is now the user's rule rather than the only way settings load.
- `bootstrap.sh` and README sent a retired `Skills/claude-setup` folder to `Skills/Archive`,
  which no longer exists; they now say to move it out of `Skills`.

### Changed

- **The roadmap was reset after a fresh review** by gpt-6.2-sol:high and gemini-4-neon-high,
  which did not see the old roadmap. `KI-25` and `ENH-18` carry over; `KI-26` is new, and
  `KI-27` to `KI-33` are grouped entries that each list the findings and old IDs they hold.
- `AGENTS.md` records two decisions the review raised again: the allowlist trusts the user's own
  repos, and cloud sessions take the standards from `main`'s tip.
- `docs/PHASE_RECORD.md` reads "No phase in flight." again.

### Removed

Closed in the roadmap reset:

- Found again and now part of a grouped entry: `KI-05`, `KI-07` (in `KI-27`); `KI-12` to
  `KI-15` (in `KI-28`); `KI-19` (in `KI-29`); `KI-21` to `KI-23` (in `KI-30`); `KI-06` (in
  `KI-31`); `KI-08`, `KI-24` (in `KI-33`).
- Below the bar and not found again: `KI-16` (a rewrite, not a loss), `KI-18`.
- No longer needed: `KI-04` (the roadmap it described is replaced), `KI-20` (Codex setup
  installs drawio as a plugin), `UNK-03` (answered by the REFERENCE fixes above), `UNK-05`
  (bootstrap makes the link on each Mac).
- Tests-only, below the bar: `ENH-11`, `ENH-14`, `ENH-16`, `ENH-17`.

## [1.5.1] - 2026-11-29

### Added

- **`KI-25`** filed: `retire-local-plugins.sh` refuses once the account sync keeps an older copy
  of a plugin beside the new one, so step 4 cannot run on a fresh Mac after a plugin's second
  release.

## [1.5.0] - 2026-11-28 — plugins from the claude.ai account

### Changed

- **Plugins come from the claude.ai account (step 4).** `dev-skills`, `drawio` and `superpowers`
  are added once on the account, which syncs them to every signed-in machine, Cowork and cloud
  sessions, and updates them after each release. The new `retire-local-plugins.sh` removes what
  earlier setups installed locally: the `dev-skills` directory marketplace and its
  `~/.claude/dev-skills` link, a legacy `localclaude` registration, and the
  `claude-plugins-official` plugins installed but switched off, plus the local `superpowers`. It
  refuses until the account's copies are on disk, and while the account's `superpowers` comes
  from another repository; it keeps an enabled plugin and reports it; `--dry-run` shows the plan.
  This closes ENH-15, apart from the Instructions-box text, now ENH-18.
- **`deny-plugin-connectors.sh` is generic.** It denies the connectors of every synced plugin,
  found through `claude plugin list --json`, except the ones passed with `--keep`; step 2 runs it
  as `--keep pdf-viewer`. It reads servers declared with or without the `mcpServers` wrapper
  (KI-17) and in `plugin.json`, inline, by file or in a list; a server file outside the plugin's
  own folder stops the run. `--keep` adds no deny and removes none.

### Added

- **The standards in cloud sessions (step 4b).** A snippet for each cloud environment's Setup
  script fetches `standards/core.md` and `standards/claude.md` from this public repository as
  data and writes `~/.claude/CLAUDE.md`, marked with the commit it came from. It runs nothing it
  downloads, refuses a standards file that is not a regular file, writes the result whole, and
  runs in its own subshell so it can follow an existing setup script.

### Removed

- **Step 2b's default-OFF plugin list.** A plugin not used is simply not installed.

## [1.4.0] - 2026-11-26 — safe settings helpers

### Fixed

- **A change made to `settings.json` while a helper runs is no longer lost (KI-11).** Both
  `blocked-folders.sh` and `deny-plugin-connectors.sh` compare the file with what they read just
  before replacing it; a changed file starts the run again from the new content, and after three
  tries the helper exits 3 and leaves it alone. The instant between the last compare and the
  rename is still unguarded, as in `install-standards.sh`. `blocked-folders` also takes a lock
  against a second run of itself, and writes its record after the settings, so a run that stops
  between the two only leaves its new rules unrecorded: they stay blocked. A run with nothing to
  change writes nothing.
- **The helpers' Python runs isolated (KI-09).** Both helpers, `install-link.sh` and step 2's quiet
  check use `python3 -I`, so a `PYTHONPATH` or a planted module cannot run with the setup's access.
- **`blocked-folders` output names no private folder (KI-10).** Folders are named by their line in
  the list and rules are counted, and no message prints the settings or record path. Step 2c tells
  the agent never to open the list to resolve a line.
- **Input checks in both helpers.** A symlinked `settings.json` is written through, not replaced,
  and keeps its mode; a folder path is normalised, and one holding a permission-pattern character
  or a control character, or naming the root folder, is left unblocked with a warning; a list or
  record that is not UTF-8 is refused; an ownership record with a line the script never writes is
  refused; `deny-plugin-connectors` takes only plain plugin names, and skips a malformed manifest
  or one outside the synced folder. A missing option value is a usage error (exit 64), and an
  inherited `CDPATH` no longer moves the wrappers' own folder.

### Changed

- **The helpers' Python moved into modules**, `claude-setup/blocked_folders.py` and
  `claude-setup/deny_plugin_connectors.py`, which the scripts run. `claude-setup/tests/hook.py`
  runs a module with its `checkpoint()` replaced, so tests can act at one stage of a run.

### Added

- **A standards rule: keep Python out of shell scripts.** Logic longer than a couple of lines goes
  in a module run with `python3 -I`.

## [1.3.0] - 2026-11-25 — the deep cut

### Changed

- **Each standards rule is stated once, by its owner (ENH-12).** `standards/core.md` opens with
  a covering line: where a rule names a skill, load it when the rule applies; if it is not
  available, the rule as written still holds, the agent says once that the skill is missing,
  doesn't rebuild its procedure from memory, and asks before any action the text does not
  settle. Rules that govern work outside a phase, and every authorization, stay whole. Procedure
  a dev-skills skill states in full is gone from the standards, leaving a one-line pointer where
  the rule must hold without the skill: the merge-method detail, the phase gate's reflog and
  stash rationale, the `Red:` record and mutation procedure, the whole-branch `/simplify` pass,
  the drift check's phase-end detail, the cost grading of abstractions and the roadmap
  lifecycle's detail. `core.md` and `claude.md` drop from 2,962 words to about 2,600.
- **Four contradictions are fixed.** Subagent work reaches origin through the main agent, with no
  "approved checkpoints"; the gate rule no longer argues from stash; the strong-model tier no
  longer lists code review, which subagents may not do; and where the commit trailer's model name
  comes from is stated once, in the core, with only the form and the settings-alias pitfall in
  `claude.md`.
- **Smaller corrections.** Inside a phase, a new branch is published only once the current
  phase's record is committed on it. A PR pushed, clean and ready is what the phase gate produces,
  not what it requires: phase-workflow's retrospective and reviews come first, and an agent
  without the skill asks before any sign-off hand-off. The before-hand-off doc duty covers every
  doc, comment and diagram label the change made wrong, wherever it sits. A branch that fixes a
  known issue carries its ID in its name. `/simplify` states its
  guardrail inline instead of pointing to a section of phase-workflow. The `AGENTS.md` rule says
  which files make Claude Code skip `AGENTS.md` under its default setting, and that a `CLAUDE.md` importing it goes beside it.
- **"Decisions taken and not taken" moves to a new `AGENTS.md`.** README keeps setup and usage,
  and ROADMAP points to each.
- **`claude-setup` states once, in its opening, that settings files are never printed**, naming
  `~/.claude.json` as well as `settings.json`; steps 2, 2b, 2c and 4 keep a short reminder.
- **`docs/KNOWN_ISSUES.md` states its scale note once**, as the dev-skills 2.2.2 template does.
  KI-05 drops the two halves 1.2.0 fixed and is rated High, as is KI-07.

### Added

- **`tests/standards.bats`** pins the covering line, each fixed contradiction on the rule it
  guards, the `AGENTS.md` lookup, the KI branch name, a clean install of the real standards files and their lint.

## [1.2.0] - 2026-11-23 — standards change report

### Added

- **`install-standards.sh` says what it did**: `created`, `adopted`, `updated (+A -R lines)`,
  counting the block's lines and not its markers, or `already current`. When the block is
  already current it writes nothing, not even the backup. `claude-setup` step 3 reports the word.
- **`bootstrap.sh` installs `osv-scanner`**, which dev-skills 2.2.0's phase-end dependency scan
  uses, and names one older than v2 with the upgrade command.

### Fixed

- **`install-standards.sh` keeps an edit made while it runs.** It reads the target once, works
  from that snapshot, and refuses if the live file changed, on the `already current` path too and
  again just before the rename; only an edit in that last instant can still be lost. An update
  keeps the target's file mode, on Linux as on macOS. A new file is staged and published with
  `ln`, so a failed write leaves nothing behind. It is created under the caller's umask, so it
  gets the mode a new file would get there, and it is written through the descriptor that created
  it, so a umask without owner write cannot stop it. A missing target folder is created under
  the caller's umask too; the script's own working files are private. Its Python runs isolated
  (`python3 -I`), so a module in the caller's folder is never imported.
- Two ROADMAP titles now match their entries, which dev-skills 2.2.0's `roadmap.py check`
  compares.

## [1.1.0] - 2026-11-20 — project-docs and September's rules

### Changed

- The standards follow dev-skills 2.1.0. `/simplify` runs at the refactor step only when the
  change added or reshaped code, and once on the whole branch diff before review. The phase-end
  docs check runs the `project-docs` name check from the repository root and reads in full each
  doc that names something the phase changed. Completed roadmap items go into the release being
  prepared. Each phase commit records a `Red:` line per test it adds or changes. `.pypirc` and
  `id_ecdsa*` join the files never read. Roadmap files exist only where the user asked for them, and
  `dev-skills:project-docs` owns their templates.

### Added

- The full set of roadmap files: `docs/KNOWN_ISSUES.md` joins ROADMAP, ENHANCEMENTS and
  OPEN_QUESTIONS, set up with `roadmap.py init`, and ROADMAP takes the `project-docs` template's
  shape. The review of this release filed KI-03, KI-04, ENH-12 and ENH-14 there.
- `claude-setup` sets `remoteControlAtStartup: true` in `~/.claude/settings.json`, so Remote
  Control starts with each eligible session.

### Fixed

- `claude-setup` merges and validates `settings.json` without printing it, in every step.
- The test suites no longer inherit `CODE_ROOT`, `CODEX_SKILLS_DIR` or `CLAUDE_CONFIG_DIR` from
  the shell running them, which could send a test's links to real folders (KI-01).
- `claude-setup` no longer reports "no private folders are blocked" when the list is missing;
  the earlier deny rules are still in place then (KI-02).

## [1.0.1] - 2026-11-18

### Fixed

- `claude-setup` no longer tries to turn off the claude.ai-synced plugins in step 2b. Those
  plugins have no `enabledPlugins` key to set, so nothing changed. Step 2 instead runs the new
  `deny-plugin-connectors.sh`, which puts every connector the `data`, `design`, `engineering`,
  `product-management` and `productivity` plugins declare into `deniedMcpServers`. The plugins'
  skills stay. It denies every plugin's copy of a shared service, since Claude Code shows only one.

## [1.0.0] - 2026-11-18

### Added

- **The standards split by tool.** `standards/core.md` holds the rules for every agent.
  `standards/claude.md`, `codex.md` and `gemini.md` hold the rules for one tool. Every rule of
  the old `standards.md` is kept, reworded only where noted under Changed.
- **`install-standards.sh <core-file> <tool-file> [target]`** joins the core with one tool file
  and installs them as a marked block. It replaces a block under the old markers once, and
  refuses a file that holds both.
- **`claude-setup`**, moved in from its own repo. `bootstrap.sh` links `Skills/claude-setup` to
  it, and refuses while the retired repo's folder is still in `Skills/`.
- Two standards: new projects keep their instructions in `AGENTS.md`, and Claude presents plans
  in plan mode.
- `claude-setup` step 2 sets a default subagent model of Sonnet. Step 2b turns off the unused
  `code-review` plugin and the claude.ai-synced plugins.
- `claude-setup` step 6 runs a health check that reports a dangling `~/.claude/skills` or a
  `claude-backup.dest` naming a missing folder. Step 2b removes the retired backend's state files.

### Changed

- Five lines are reworded so the core reads true for any agent: "Claude runs them" becomes "you
  run them", the double-quoting reason no longer names Claude's path check, and the docs rules
  name the project instructions file as `AGENTS.md`, or `CLAUDE.md` in older repos.
- The block markers are now `global standards (managed by dev-setup)`, and backups go to
  `.standards.bak`.
- The standards name skills by their current names, `dev-skills:` for the plugin's skills, and
  the trailer example gives the form instead of a model name.

### Removed

- `standards.md`, replaced by `standards/`.
- The `license: MIT` field in `claude-setup`'s frontmatter. dev-setup is a private repo with no
  LICENSE file.
