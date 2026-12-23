# dev-setup

Private setup for this user's machines. This repo holds the first step on a new machine, the
global standards for every coding agent, and the Claude Code setup skill. The other setup skills
are their own repos under `Code/Skills/`.

**This is a personal setup, not meant for reuse.** It is public so cloud Claude Code sessions can
read the standards directly. It encodes one person's machines, folders and plugins; take ideas
from it, but expect to change most of it.

| Path | What it is |
| --- | --- |
| `bootstrap.sh` | Links the skills, `claude-setup` included, so Claude Code and Codex can load them, and installs the shared tools |
| `install-link.sh` | Replaces a link or folder with a verified link, keeping a real folder at `<link>.local.bak` |
| `repo-policies.sh` | Applies the GitHub merge, branch and security policies to one repo, or checks it against them |
| `standards/core.md` | The global standards every agent follows |
| `standards/claude.md`, `codex.md`, `gemini.md` | The rules for one tool, joined after the core |
| `install-standards.sh` | Joins the core with one tool file and installs them as a marked block |
| `claude-setup/` | The `/claude-setup` skill: Claude Code's settings, plugins, private-folder rules, standards and the session hook that checks a repo's policies |
| `markdownlint.jsonc` | The lint config `bootstrap.sh` writes to `~/.markdownlint.jsonc` when none exists |
| `.github/` | The workflow that tags each release when its PR merges, and the script it runs |
| `AGENTS.md` | Notes for agents working here, and the decisions taken and not taken |

## New machine

Before you start, install what `bootstrap.sh` and the skills assume: [Homebrew](https://brew.sh),
`python3` (`xcode-select --install` provides it), and the Claude Code CLI, signed in.
`bootstrap.sh` installs the rest with Homebrew.

1. Let Google Drive sync `Code/`. This repo sits at `Code/dev-setup`, and the skill repos at
   `Code/Skills/<name>`.
2. Run `bash "<Code>/dev-setup/bootstrap.sh"`. Set `CODEX_SKILLS_DIR` to link the skills into
   Codex too. If `Code/Skills/claude-setup` is a real folder, it is the retired repo: move it out
   of `Code/Skills` first, or bootstrap stops.
3. Quit and reopen Claude Code (Cmd+Q, not Reload Window) and Codex.
4. In Claude Code, run `/claude-setup`.
5. Run `/claude-backup` to install the transcript backup.
6. Run `/project-env` in each project that needs a Python or Node environment.

`bootstrap.sh` is safe to rerun. It does only what must happen before any skill can load. Tool
configuration, including moving plugins to the claude.ai account, belongs to each tool's setup skill.

## New GitHub repo

GitHub has no account-wide default for these settings on a personal account. After the first
commit is on the default branch, run:

```bash
bash "<Code>/dev-setup/repo-policies.sh" <owner>/<repo>
```

It allows squash merges only, deletes branches after a merge, and protects the default branch:
changes need a PR, history stays linear, conversations must be resolved, nobody can force-push or
delete it, and admins are not exempt. It turns on Dependabot alerts and security updates. A public
repo also gets secret scanning, push protection and private vulnerability reporting.

It is safe to rerun on a repo whose settings drifted, and it keeps the CI checks the repo
requires. It does not choose those checks or set up CodeQL, since both depend on the repo's code.

Put `--check` before the repo name to list what differs and change nothing. It exits 0 when the
repo follows the policies, 1 when something differs, and 2 when GitHub cannot be read or the repo
is archived. On this user's Macs, a session hook runs the check when Claude Code opens a repo.

**A repo with a CHANGELOG** gets its releases from GitHub: when a PR that changes
`CHANGELOG.md` merges, the newest version is tagged and gets a release page made from its section.
Add `.github/workflows/tag-release.yml`:

```yaml
name: tag release

# Releases the newest CHANGELOG.md version when its PR merges. The work is in dev-setup's workflow.
on:
  push:
    branches: [main]
    paths: [CHANGELOG.md]

jobs:
  tag:
    permissions:
      contents: write
    uses: rahulragunathan/dev-setup/.github/workflows/tag-release.yml@main
```

**A private repo** cannot have GitHub's secret scanning, so gitleaks does it. It misses secrets in
files Git treats as binary (KI-35). Copy
`.githooks/pre-commit` from this repo, run `git config core.hooksPath .githooks` once in each
clone, and add `.github/workflows/gitleaks.yml`:

```yaml
name: gitleaks

# Scans the full history for secrets. The work is in dev-setup's workflow.
on:
  push:
  pull_request:

jobs:
  scan:
    permissions:
      contents: read
    uses: rahulragunathan/dev-setup/.github/workflows/gitleaks.yml@main
```

## Markdown lint in VS Code

The CLI reads `~/.markdownlint.jsonc` when given `--config`. The VS Code extension reads its own
defaults unless told otherwise. To make them agree, add this key to VS Code's Settings (JSON):

```json
"markdownlint.configFile": "${userHome}/.markdownlint.jsonc"
```

Without it, the editor flags roadmap anchors, repeated CHANGELOG headings and continued numbered
lists that the CLI accepts. Nothing breaks; the CLI is the gate.

## Tests

`bats tests/ claude-setup/tests/` runs every test. `tests/bootstrap.bats` uses a fake home
directory, a fake `Code` tree and a fake `brew`. The installer and claude-setup tests work in
temporary folders, most with a fake home. None of them touches the real machine.
`claude-setup/tests/hook.py` runs a helper module with its `checkpoint()` replaced, so a test can
edit the settings file or stop the run at one named stage.
`tests/standards.bats` reads the real standards files, installs them into a temporary folder, and
lints the result when `markdownlint-cli2` is installed.
