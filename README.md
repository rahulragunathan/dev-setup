# dev-setup

Private setup for this user's machines. This repo holds the first step on a new machine, the
global standards for every coding agent, and the Claude Code setup skill. The other setup skills
are their own repos under `Code/Skills/`.

| Path | What it is |
| --- | --- |
| `bootstrap.sh` | Links the skills, `claude-setup` included, so Claude Code and Codex can load them, and installs the shared tools |
| `install-link.sh` | Replaces a link or folder with a verified link, keeping a real folder at `<link>.local.bak` |
| `standards/core.md` | The global standards every agent follows |
| `standards/claude.md`, `codex.md`, `gemini.md` | The rules for one tool, joined after the core |
| `install-standards.sh` | Joins the core with one tool file and installs them as a marked block |
| `claude-setup/` | The `/claude-setup` skill: Claude Code's settings, plugins, private-folder rules and standards |
| `markdownlint.jsonc` | The lint config `bootstrap.sh` writes to `~/.markdownlint.jsonc` when none exists |

## New machine

1. Let Google Drive sync `Code/`. This repo sits at `Code/dev-setup`, and the skill repos at
   `Code/Skills/<name>`.
2. Run `bash "<Code>/dev-setup/bootstrap.sh"`. Set `CODEX_SKILLS_DIR` to link the skills into
   Codex too. If `Code/Skills/claude-setup` is a real folder, it is the retired repo: move it to
   `Code/Skills/Archive` first, or bootstrap stops.
3. Quit and reopen Claude Code (Cmd+Q, not Reload Window) and Codex.
4. In Claude Code, run `/claude-setup`.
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

`bats tests/ claude-setup/tests/` runs every test against a fake home directory and a fake `Code` tree, with `brew`
faked. They never touch the real machine.

## Decisions taken and not taken

**The standards live here, not in a setup skill.** Every tool installs them through one
`install-standards.sh`, so no setup skill owns them. As real Markdown files they are also covered
by the lint gate, which a block quoted inside a skill was not.

**A straight split, not September's deep cut.** The 2026-09 plan cut the standards to about 575
words and moved the procedures into the dev-skills skills. Those skills change only later, so
cutting now would drop rules no skill holds yet. Every rule was kept and sorted into the core or
a tool file.

**claude-setup lives here, not in its own repo.** It was the only setup skill that installs the
standards, so it moved beside them. Its history up to v3.1.0 stays in the archived
`claude-setup` repo.

**No `development-standards` skill.** Proposed for the `## Development process` and
`### Subagents` sections, which are the largest in the standards block. Rejected: what remains
after the procedures move out is almost entirely prohibitions, and a prohibition only works
while it is resident — a skill you have to invoke cannot stop you doing something you did not
know was forbidden. The procedures that could move already have owners (`phase-workflow`,
`design-review`, `external-review`), so a new skill would be a third home for material that
has two.
