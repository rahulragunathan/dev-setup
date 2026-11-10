# dev-setup

Private setup for this user's machines. This repo holds the first step on a new machine and the
global standards. Each setup skill is its own repo under `Code/Skills/`.

| Path | What it is |
| --- | --- |
| `bootstrap.sh` | Links the skills so Claude Code and Codex can load them, and installs the shared tools |
| `install-link.sh` | Replaces a link or folder with a verified link, keeping a real folder at `<link>.local.bak` |
| `standards.md` | The global standards, which `claude-setup` installs into `~/.claude/CLAUDE.md` |
| `markdownlint.jsonc` | The lint config `bootstrap.sh` writes to `~/.markdownlint.jsonc` when none exists |

## New machine

1. Let Google Drive sync `Code/`. This repo sits at `Code/dev-setup`, and the skill repos at
   `Code/Skills/<name>`.
2. Run `bash "<Code>/dev-setup/bootstrap.sh"`. Set `CODEX_SKILLS_DIR` to link the skills into
   Codex too.
3. Quit and reopen Claude Code (Cmd+Q, not Reload Window) and Codex.
4. In Claude Code, run `/claude-setup`. In Codex, run codex-setup.
5. Run `/claude-backup` to install the transcript backup.
6. Run `/project-env` in each project that needs a Python or Node environment.

`bootstrap.sh` is safe to rerun. It does only what must happen before any skill can load. Tool
configuration, including registering the dev-skills plugin, belongs to each tool's setup skill.

## Markdown lint in VS Code

The CLI reads `~/.markdownlint.jsonc` when given `--config`. The VS Code extension reads its own
defaults unless told otherwise. To make them agree, add this key to VS Code's Settings (JSON):

```json
"markdownlint.configFile": "${userHome}/.markdownlint.jsonc"
```

Without it, the editor flags roadmap anchors, repeated CHANGELOG headings and continued numbered
lists that the CLI accepts. Nothing breaks; the CLI is the gate.

## Tests

`bats tests/` runs every test against a fake home directory and a fake `Code` tree, with `brew`
faked. They never touch the real machine.

## Decisions taken and not taken

**The standards live here, not in `claude-setup`.** Claude Code and Codex both install them, so
neither setup skill owns them. As a real Markdown file they are also covered by the lint gate,
which a block quoted inside a skill was not.

**No `development-standards` skill.** Proposed for the `## Development process` and
`### Subagents` sections, which are the largest in the standards block. Rejected: what remains
after the procedures move out is almost entirely prohibitions, and a prohibition only works
while it is resident — a skill you have to invoke cannot stop you doing something you did not
know was forbidden. The procedures that could move already have owners (`phase-workflow`,
`design-review`, `external-review`), so a new skill would be a third home for material that
has two.
