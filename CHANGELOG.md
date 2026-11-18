# Changelog

All notable changes to `dev-setup` are recorded here.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project
follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html). Before 1.0.0 this repo had no
releases. The `claude-setup` skill's history up to its v3.1.0 is in the archived `claude-setup`
repo.

## [Unreleased]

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
