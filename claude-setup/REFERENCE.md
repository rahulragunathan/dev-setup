# claude-setup — reference & troubleshooting

Why each rule in `SKILL.md` exists, and how to debug "I allow-listed it but still get prompted." Derived empirically on macOS with the Claude Code VS Code extension, projects living under Google Drive (`…/My Drive/…`).

## The permission model in one paragraph

`~/.claude/settings.json` (`permissions.allow` / `deny`) is the declarative, cross-project allowlist — it applies to every project. A Bash command is auto-approved only when **every** segment of the command (split on `&&`, `||`, `|`, `;`) matches an allow rule, the command has no risky construct, **and** every file path it touches is inside a trusted root. Built-in read-only commands and the selected permission mode also affect approval; this allowlist alone does not determine every prompt. A `deny` rule is un-appealable — it blocks even at an approval prompt and in accept-edits/bypass modes — so reserve it for catastrophes and for the private folders of step 2c.

## Gotchas that cause "still prompting" despite an allowlist

1. **Overbroad Bash rule syntax.** `Bash(cmd:*)` and `Bash(cmd *)` preserve a command boundary.
   `Bash(cmd*)` matches longer command names too. The
   [permission reference](https://code.claude.com/docs/en/permissions) documents both forms.

2. **Treat every edit as needing a full restart.** Claude Code reloads some settings while it runs, but which ones varies by version, and a restart is the one step that always works. The VS Code extension runs one long-lived `claude` process per chat tab, several launched with `--resume`. "Developer: Reload Window" *resumes* those same processes with stale in-memory config. Only **`Cmd+Q` + reopen** (or a brand-new session) re-reads the file. A "new chat" in the same window is often not enough. Check with `ps -ax | grep "[c]laude"`.

3. **Workspace-boundary gate.** An allow-listed command STILL prompts if it touches a path **outside** the trusted roots = the project cwd plus any `--add-dir` directories. Home dir, `/tmp`, a sibling repo are out of scope. Widen with `permissions.additionalDirectories` if genuinely needed.

4. **Backslash-escaped spaces break the boundary check.** `…/My\ Drive/…` gets mis-tokenized, so path extraction for gate #3 fails → an in-scope path is treated as out-of-scope → prompt, even for a clean allow-listed `grep`. **Always double-quote paths:** `"…/My Drive/…"`. Since repos live under `My Drive`, every absolute path has a space. With quoted paths, `2>/dev/null` redirects and regex metacharacters do NOT prompt.

5. **`cd` in a compound command can trip a prompt** even with `Bash(cd:*)` allowed: after `cd "…"`, the relative paths that follow can't be statically verified as in-scope. Prefer absolute double-quoted paths and avoid long `cd && … && …` chains. Best of all, prefer the native **Grep / Glob / Read** tools — they never go through Bash permissions.

6. **"Always allow" clicks are per machine and per project.** They are saved in the project's `.claude/settings.local.json`, NOT in `~/.claude/settings.json`, and every repo's `.gitignore` lists `.claude/`, so they never sync or commit. The durable, portable allowlist is `~/.claude/settings.json`.

## Plugin & skills loading

- **Two load paths.** Loose skills (each setup skill: `claude-backup`, `local-models`, `project-env`, `claude-setup`) load via the `~/.claude/skills` → Drive `Skills/` **symlink** that `dev-setup/bootstrap.sh` makes (every subfolder with a top-level `SKILL.md`). Plugins (`dev-skills`, `drawio`, `superpowers`) come from the **claude.ai account**: added there once, they sync to `~/.claude/plugins/synced/` on every signed-in machine, and to Cowork and cloud sessions. The checkouts under Drive `Plugins/` are for development only; `claude --plugin-dir <checkout>` loads one for a session.
- **Plugin skills are namespaced** in Claude Code (`/dev-skills:phase-workflow`); the global standards name them that way too (`dev-skills:phase-workflow`, `superpowers:brainstorming`). Each mention says where a rule's detail lives, so the rule still holds for a tool that cannot load the skill.
- **Account plugins update themselves.** A marketplace added on claude.ai with **Sync automatically** on follows its GitHub repository; a signed-in session downloads new versions at start, then asks for `/reload-plugins`. A plugin updates only when its `plugin.json` version changes.
- **A local install of the same name wins.** While a plugin is installed locally, its synced copy is listed as not loaded (`claude plugin list --json` shows it with version `unknown` and no install path). That is why `retire-local-plugins.sh` removes the local installs once the synced copies are on disk.
- **A plugin not used is not installed.** Earlier versions kept eleven `claude-plugins-official` plugins installed but switched off, to save the context their skill descriptions cost. With every plugin on the account, the simpler rule is to install only what is used.
- **Connector denial is per machine.** `deny-plugin-connectors.sh` writes this Mac's `deniedMcpServers`; cloud sessions do not read it.

## Why these specific commands

- **Allowed for routine exploration:** `cd ls find grep head tail cat diff echo ps wc sort uniq cut tr nl column jq` + the `Grep`/`Glob`/`Read` tools. This is a prompt-reduction list, not a security boundary. Test runners and formatters in the allowlist can execute code and write files.
- **Allowed despite writing — the everyday dev loop.** `pytest`, `black`, `ruff` and `markdownlint-cli2` run project code or rewrite files, and are allow-listed anyway because they are invoked constantly and are project-scoped. `ruff check --fix` and `markdownlint-cli2 --fix` are covered by deliberately broad shared prefixes; that is accepted, not overlooked. The venv forms (`.venv/bin/python -m pytest`, `.venv/bin/ruff`, …) are listed separately because a bare `pytest` rule never matches them. `uv` is allowed for env creation, interpreter installation and inspection; it can download Python. `uv pip install` and the external environment scripts are not allow-listed. `npm test` and `npx vitest` are allowed; `npm run` and `npm install` are not.
- **Denied (catastrophic):** root/home recursive force-deletes, `--no-preserve-root`, `mkfs`, `dd`, `shutdown`, `reboot`. Prefix matching is literal — `rm --recursive --force /` or flag reordering won't match, so the real protection is still the default prompt on everything non-allow-listed.
- **Deliberately NOT allowed (so they still prompt):** `sed` (`-i` writes), `awk`, `tee`, `xargs` (`find | xargs rm` would bypass the "ask before file changes" intent), and any `> realfile` redirect. **`rm` is never allow-listed**, so every delete asks first; to delete use `rm -r` (no `-f`), `rmdir`, or Finder. The deny rules match only `rm -rf` (or `-fr`) on `/` or `~` itself and `--no-preserve-root`: `rm -rf /Users/x` or `rm -rf ~/x` is not denied, only prompted.

## Private folders

Step 2c turns `~/.config/dev-setup/blocked-folders` into two deny rules per folder:
`Read(//<path>/**)` and `Edit(//<path>/**)`. The leading `//` marks an absolute path. Spaces in the
path need no escaping.

**Measured on Claude Code 2.1.322 (2026-11-10)**, with `claude -p` against a scratch folder whose
path has spaces, a control run without the rules, and a sibling folder left open:

| Access to the blocked folder | Without the rules | With the rules |
| --- | --- | --- |
| `Read` tool | content returned | refused: "File is in a directory that is denied by your permission settings" |
| `Grep` tool | content returned | refused |
| `Glob` tool | file names returned | no files returned, with no error |
| Bash `cat`, `grep`, `ls` naming the folder | content or names returned | refused: "Permission to use Bash … has been denied" |
| `Write` tool | file changed | refused; file unchanged |
| The open sibling folder | readable | still readable and writable |

The Bash refusals are hard denies, not prompts: a command that only needs approval reports "needs
approval" instead. Re-run this check after a major Claude Code update.

**What the rules do not cover:**

- **A search started above the folder.** `grep -r pattern .` run from `My Drive` or a parent of the
  blocked folder returned the blocked file's content in the check above. The rule matches paths a
  command names, and that command names only `.`.
- **Scripts that open files themselves**, such as a Python or Node program. The docs say so too.
- **Cowork and the desktop app.** How path-scoped deny rules behave there is not documented, so
  assume they do not apply.
- **The Google Drive connector**, which reads Drive through its own API. It stays on by choice.
- **A folder whose path holds a pattern character** (`*`, `?`, `[`, `]`, `{`, `}` or `\`). Its rule
  would match other paths too, so the helper writes none and warns with the folder's list line.

They stop an agent stumbling into a folder. They are not a security boundary; the sandbox is, and
it is not used here.

## What this skill does not own

- **Skill links and shared tools** — `dev-setup/bootstrap.sh`: the `~/.claude/skills` link, the
  Codex skill links, markdownlint and its `~/.markdownlint.jsonc`, `bats`, `gh`, `osv-scanner`.
- **The global standards text** — `dev-setup/standards/`, with `install-standards.sh` beside it.
  This skill only runs the installer.
- **The Drive backup** — `claude-backup`. The Stop hook, `claude-backup.sh`, the destination file
  and the rsync flag choices are documented there.
- **The local-model shell settings** — `local-models` documents the `HF_HOME` and `local-llm` lines
  in `~/.zshrc`. `claude-setup` never writes `~/.zshrc`.

## Other useful facts

- VS Code extension sessions run `--permission-mode acceptEdits`, which auto-applies Edit/Write file edits. Cycle with **Shift+Tab** to approve edits too. (Deny rules still hard-block destructive bash regardless of mode.)
- A broken `settings.json` (invalid JSON) silently disables **all** settings in that file — always validate after editing.
- Settings precedence: managed → user (`~/.claude/settings.json`) → project (`.claude/settings.json`) → local (`.claude/settings.local.json`) → CLI flags. Allow/deny arrays merge across sources.

## Second-machine order

The full order is in the `dev-setup` README. For this skill: run `bootstrap.sh` first, then this
skill's steps 2 to 4, then Cmd+Q and reopen.
