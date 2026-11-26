---
name: claude-setup
description: Set up or refresh Claude Code configuration on a machine — settings allowlist and denylist, deny rules for this machine's private folders, plugin pruning, the global standards in ~/.claude/CLAUDE.md as a managed block, and registering the dev-skills plugin. Use when configuring a new machine, updating the standards, or cutting down permission prompts. It lives in dev-setup; run dev-setup's bootstrap.sh first, which links the skills, this one included, and installs the shared tools.
---

# claude-setup

Bootstrap a machine's Claude Code config with the user's preferred conventions:

- A **fewer-prompts allowlist** + **destructive-command denylist** in `~/.claude/settings.json`, plus deny rules for the private folders this machine lists (step 2c). **It is not a security boundary and must not be described as one:** `cat`/`echo` redirection writes, formatters have fix modes, and `pytest` executes arbitrary project code. It is a list of commands already judged safe, so they stop prompting. Adding argument-level criteria would re-attempt the impossible — a prefix rule cannot inspect arguments.
- The user's **complete global standards** in `~/.claude/CLAUDE.md` (shell/path rules that stop spurious permission prompts on cloud-synced "My Drive" paths, git conventions, and the TDD + phase-workflow development process), carried in a **managed block** so a re-run reconciles a stale file up to the current standard.
- **The `dev-skills` plugin**, registered through a local marketplace pointing at its checkout under `Code/Plugins`.

This skill lives in `dev-setup/claude-setup/`. `dev-setup/bootstrap.sh` runs first: it links `~/.claude/skills` to `Code/Skills`, links `Skills/claude-setup` to this folder, and installs markdownlint, `bats`, `gh` and `osv-scanner`. The transcript backup is `claude-backup`'s, and runs separately.

Its write footprint is `~/.claude/`, the top-level `~/.claude.json`, and the `~/.claude/dev-skills` symlink. It does **not** touch `~/.zshrc` or any editor configuration. Idempotent — safe to re-run,
and it **merges** into existing config rather than clobbering it. See `REFERENCE.md` (next to
this file) for the full rationale and troubleshooting.

**Settings files are never printed.** `~/.claude/settings.json` and `~/.claude.json` can hold
values under `env`, tokens and headers, so every step that touches either loads and writes it
inside one script, reports only the names of the keys it changed, and validates without
printing a value.

## When to use

- Setting up Claude Code on a new computer.
- Replicating or refreshing this permission setup.
- Reducing repetitive permission prompts for read-only exploration commands.

## Steps — perform in order

### 1. Locate the config dir

`~/.claude`, or `$CLAUDE_CONFIG_DIR` when that is set: the helpers and the quiet check below
follow it too. All paths below are under it.

### 2. Merge `settings.json` permissions in the config dir

**Merge in place if the file exists, without printing it** (see the opening). Preserve `model`, `enabledPlugins`, `effortLevel`, prior `allow`/`deny`, etc. Ensure `permissions.allow` is the **union** (deduplicated) of its current entries and the list below, likewise `permissions.deny`. If the file doesn't exist, create it with a `permissions` block and the settings the rules below name.

`permissions.allow` must include:

```json
[
  "Grep", "Glob", "Read",
  "Bash(cd:*)", "Bash(ls:*)", "Bash(find:*)", "Bash(grep:*)", "Bash(head:*)",
  "Bash(tail:*)", "Bash(cat:*)", "Bash(diff:*)", "Bash(echo:*)", "Bash(ps:*)",
  "Bash(wc:*)", "Bash(sort:*)", "Bash(uniq:*)", "Bash(cut:*)", "Bash(tr:*)",
  "Bash(nl:*)", "Bash(column:*)", "Bash(jq:*)",
  "Bash(pytest:*)", "Bash(black:*)", "Bash(ruff:*)",
  "Bash(python -m pytest:*)", "Bash(python3 -m pytest:*)",
  "Bash(.venv/bin/python -m pytest:*)", "Bash(.venv/bin/pytest:*)",
  "Bash(.venv/bin/ruff:*)", "Bash(.venv/bin/black:*)",
  "Bash(uv venv:*)", "Bash(uv python install:*)", "Bash(uv python list:*)",
  "Bash(uv pip list:*)", "Bash(uv pip freeze:*)",
  "Bash(npm test:*)", "Bash(npx vitest:*)",
  "Bash(markdownlint-cli2:*)"
]
```

`permissions.deny` must include:

```json
[
  "Bash(rm -rf /:*)", "Bash(rm -fr /:*)", "Bash(rm -rf ~:*)", "Bash(rm -fr ~:*)",
  "Bash(rm -rf --no-preserve-root:*)", "Bash(mkfs:*)", "Bash(dd:*)",
  "Bash(shutdown:*)", "Bash(reboot:*)"
]
```

Rules that matter:

- **Keep the command boundary in prefix rules.** This configuration uses `Bash(cmd:*)`;
  `Bash(cmd *)` is equivalent. `Bash(cmd*)` also matches command names beginning with `cmd`,
  so it is broader, not inert. See the [permission reference](https://code.claude.com/docs/en/permissions).
- **Do NOT add `sed`, `awk`, `tee`, `xargs`, or a blanket `Bash(*)`.** They can modify files; leaving them to prompt is intentional.
- **`pytest`/`black`/`ruff` are a deliberate exception to the read-only rule** — they run project code / rewrite files, but they're the everyday dev loop and project-scoped, so they're allow-listed on purpose. Note `Bash(ruff:*)` also permits `ruff check --fix` (edits code); that's accepted, since `ruff format` and `ruff check` share the deliberately broad `ruff` allow rule.
- **The venv forms are allow-listed too** (`.venv/bin/python -m pytest`, `.venv/bin/pytest`, `.venv/bin/ruff`, `.venv/bin/black`, plus bare `python -m pytest`). A bare `Bash(pytest:*)` never matches the venv-path invocation the Python convention actually uses, so the everyday test run still prompted — and stayed exposed to permission-classifier outages. These prefixes make routine test/format runs prompt-free.
- **uv is allow-listed for environment creation, Python installation and inspection**
  (`uv venv`, `uv python install`, `uv python list`, `uv pip list`, `uv pip freeze`).
  [uv can download and install a Python interpreter](https://docs.astral.sh/uv/concepts/python-versions/),
  including during env creation. That is an accepted installation capability. `uv pip install`
  remains outside this allowlist. These prefixes do not approve the external
  `standardize-*-envs.sh` wrapper commands themselves.
- **Node's everyday test loop is allow-listed the same way** (`npm test`, `npx vitest`), run from the project root through the `node_modules` symlink. `npm run` is deliberately left out: it executes whatever a project's `package.json` defines, so it stays a conscious approval. So does `npm install`, which additionally replaces the symlink with a real directory on Drive (see `project-env`).
- **`markdownlint-cli2` is allow-listed on the same terms as `ruff`.** It reads by default but rewrites files with `--fix`, and this configuration deliberately grants their shared prefix. It's the everyday docs loop, so the write case is accepted rather than prompted. `dev-setup/bootstrap.sh` installs it.
- **Deliberately no leading `*`.** Bash rules do accept `*` anywhere, so `Bash(*.venv/bin/python -m pytest*)` would also catch absolute paths — but a leading wildcard in an **allow** rule matches arbitrary text before the venv path, which is a wider grant than intended. The relative prefixes are exact, so the standard is: run tests and formatters from the project root with the relative path (recorded in the CLAUDE.md `### Project environments` section, with the detail in `project-env`). An absolute venv path prompts, by design.
- **Default subagent model: Sonnet.** Merge `"env": {"CLAUDE_CODE_SUBAGENT_MODEL": "sonnet"}` into the file, leaving any other `env` keys alone. A subagent spawned with no model then runs on Sonnet, per the model-tiering standard. A model passed at spawn, or a `model` field in the agent's definition, still wins, so reviews that name the strongest model keep it. (`CLAUDE_CODE_SUBAGENT_MODEL_FORCE` would override those too; it is deliberately not set.)
- **Remote Control at startup.** Set the top-level key `"remoteControlAtStartup": true`, the
  user's standing preference, whether the key is missing or `false`, so Remote Control starts
  with each eligible session instead of by hand. A project's own settings can still turn it off.
- **Deny the claude.ai-synced plugins' unused connectors.** The `data`, `design`, `engineering`,
  `product-management` and `productivity` plugins from claude.ai bring connectors to services this
  user does not sign in to, and each fails at every start. Keep the plugins' skills and deny only
  their connectors:

  ```bash
  bash "$HOME/.claude/skills/claude-setup/deny-plugin-connectors.sh" data design engineering product-management productivity
  ```

  It reads each plugin's own connector list, so a plugin that adds one is covered on the next run,
  and merges `plugin:<plugin>:<server>` names into `deniedMcpServers`, keeping any entries already
  there. Several plugins declare the same service and Claude Code shows only one copy, so it denies
  every plugin's copy. The `/mcp` toggle cannot do this: it is saved per project in `~/.claude.json`.
  Standalone claude.ai connectors such as `claude.ai Slack` are separate and unaffected. Exit 3
  means another program changed `settings.json` on each of three tries; nothing changed, so rerun
  the command.
- **Validate after writing**, without printing the file: `python3 -I -c 'import json,os; json.load(open(os.path.join(os.environ.get("CLAUDE_CONFIG_DIR") or os.path.expanduser("~/.claude"), "settings.json")))' 2>/dev/null && echo valid || { echo invalid; false; }`. It reads the folder step 1 named, prints no path when the file is broken, and fails on `invalid`. Malformed JSON silently disables **all** settings in the file.

### 2b. Reconcile plugin enablement + remove stale artifacts

Every enabled plugin's skill descriptions sit in **every** session's context (skill bodies load on invoke, but routing = the in-context description), so unused plugins are a permanent token tax. Normalize this machine to the canonical defaults; per-machine overrides are legitimate — the user can flip any back on for a work session (`/plugin` → enable → full Cmd+Q restart).

**Canonical default-OFF list** — for each of these *present* in `settings.json` → `enabledPlugins` (edited without printing the file), set its value to `false` (merge: never touch plugins not installed on this machine, never remove keys, never clobber other settings; validate with the quiet check from step 2 (`json.load`, then `valid`) after):

| Plugin | Re-enable when |
| --- | --- |
| `huggingface-skills@claude-plugins-official` | doing local-model / HF work (`local-models` orchestrates it) — the biggest context win, ~25 skills with long descriptions |
| `firebase@claude-plugins-official` | working on a Firebase project |
| `mcp-server-dev@claude-plugins-official` | building an MCP server |
| `feature-dev@claude-plugins-official` | (generally stays off — overlaps the superpowers workflow) |
| `code-simplifier@claude-plugins-official` | (stays off — not a coverage overlap. It is an autonomous editing agent whose coding standards are hardcoded to ES modules/React/TypeScript rather than this stack, and its "refine proactively without explicit requests" posture fights the phase gate. Built-in `/simplify` is diff-scoped and invoked; its guardrail lives in `phase-workflow` §3 step 2) |
| `pr-review-toolkit@claude-plugins-official` | wanting its specialized PR-review agents (zero uses in first month; its agent descriptions cost ~1.6k est. resident tokens) |
| `claude-md-management@claude-plugins-official` | auditing CLAUDE.md files (zero uses; `/doctor` covers the audit) |
| `skill-creator@claude-plugins-official` | running skill evals/benchmarks (zero uses; `superpowers:writing-skills` covers authoring) |
| `frontend-design@claude-plugins-official` | doing UI/visual design work (zero uses so far) |
| `github@claude-plugins-official` | wanting its GitHub commands (zero uses; the `gh` CLI is used directly instead) |
| `code-review@claude-plugins-official` | (stays off — the built-in `/code-review` covers it) |

**Canonical stale-artifact removal list** — delete if present (use `rm` without `-f`, per the delete conventions):

- The retired `claude-toggle-backend` skill's state files: `~/.claude/local-backend`,
  `llama-server.log`, `llama-server.model`, `llama-server.pid`, `llama-server.port`,
  `llama-last-model`, `mlx-server.log`, `mlx-server.model`, `mlx-server.pid`, `mlx-server.port` and
  `mlx-last-model`, all under `~/.claude/`. Nothing reads them since that skill was archived.
- `~/.claude/commands/use-anthropic.md`, `~/.claude/commands/use-ollama.md` — obsolete; their `cp settings.*.json → settings.json` would clobber the allowlist/hooks, and the source files they copy no longer exist.

**Background auto-updates ON** — ensure `"autoUpdates": true` in `~/.claude.json` (top level). This file holds machine state and per-project permission grants, so edit it **key-scoped** (`jq` or `python3 -I` setting just that key — never rewrite or template the whole file). A legacy `autoUpdates: false` leaves the install silently going stale; the user's standard is auto-update on.

Finish with the usual reminder: changes take effect only after a full Cmd+Q + reopen.

### 2c. Block private folders

Some folders under Drive hold private material that cloud agents must not read. Which folders is
the user's choice on each machine, so this skill names none and never proposes any. The list is
`~/.config/dev-setup/blocked-folders`: one absolute folder path per line, with `#` comments and
blank lines allowed. It lives outside Drive, so it never syncs between machines, and it is
tool-neutral, so other agents' setup reads the same file.

```bash
bash "$HOME/.claude/skills/claude-setup/blocked-folders.sh"
```

The script gives each listed folder a `Read` and an `Edit` deny rule. **It only adds rules; it
never removes one**, since it cannot prove a rule is still its own while Claude Code and editors
also write `settings.json`. A folder taken off the list keeps its rules, which only over-blocks;
the script counts them in `warning: N rules from folders no longer listed are still in the
settings file`, from the record it keeps in `blocked-folders.rules` beside `settings.json`. Tell the
user they can remove those rules by hand, in `settings.json` under `permissions.deny`; do not do it
for them, and do not print the file. Report its output to the user as it is, including any `missing folder:` line (still blocked, since Drive may not
have synced it yet) and any `warning:` line. The output names a folder by its line in the list,
never by its path. **Never open the list** to say which folder a line means: the user can look it
up, and its paths must stay out of the transcript.

- **Exit 2 (`not set up: no list at the list path`) or the empty-list warning means no folder is
  blocked on this machine.** Say so prominently here and again in step 6's report, with the list's
  default path above and its format. A missing list changes nothing, so deleting it by accident never unblocks a folder.
- **Exit 1.** The message says which of these it is:
  - `settings.json` is not valid JSON, holds JSON the script cannot rewrite unchanged (a repeated
    key, a number out of range), has no usable `permissions.deny` list, or is not a regular file.
    Nothing changed. Fix it without printing it, validate with the quiet check from step 2, and
    rerun.
  - The list or a file beside `settings.json` is unusable: not UTF-8, or not a regular file.
    Nothing changed. Tell the user; do not open either file.
  - The list and the files beside `settings.json` name the same file, or a file operation failed.
    Tell the user.
  - `the settings file was updated, but the record could not be written`. The rules are in
    place; rerun the step so the leftover count is right.
- **Exit 3** means another program changed `settings.json` on each of three tries. Nothing
  changed; rerun the step.
- **These rules are not a security boundary.** They stop an agent stumbling into a folder. What they
  do not cover is in `REFERENCE.md`, "Private folders"; tell the user that too.

### 3. Reconcile `~/.claude/CLAUDE.md` to the complete standards

This is the user's **complete global standard** — the goal is that a re-run brings a *stale* file **up to date**, not merely appends the sections when they're absent. So **reconcile**, don't just check-for-presence. The canonical block is wrapped in managed markers so re-runs can replace it cleanly.

**Install it with dev-setup's script, not by hand.** The standards are `dev-setup/standards/core.md`,
shared by every tool, joined with `standards/claude.md`:

```bash
CODE_ROOT="$(dirname -- "$(cd "$HOME/.claude/skills" && pwd -P)")"
bash "$CODE_ROOT/dev-setup/install-standards.sh" "$CODE_ROOT/dev-setup/standards/core.md" "$CODE_ROOT/dev-setup/standards/claude.md" "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/CLAUDE.md"
```

It prints what it did: `created`, `adopted`, `updated (+A -R lines)`, or `already current`, when it wrote nothing, not even the backup. Report that word to the user, with the counts for `updated`.

The script does the rest, and it is what the tests cover. It matches whole marker lines only,
refuses a file with more than one managed block or with unbalanced markers, refuses a symlinked
target including a dangling one, assembles a candidate and verifies *that* before it replaces
anything, and preserves content outside the block. Existing unmarked files require explicit
adoption: review their content, remove or mark stale standards, then run `install-standards.sh --adopt <core-file> <tool-file> [target]` to preserve
the remaining personal content and append the canonical block. Headings do not establish ownership.
Unmarked-file refusals leave both the target and any existing backup unchanged. Each of those
is a way this step has gone wrong or could: a re-run must bring a stale file up to date rather than append to it, and a bad
slice here corrupts the file that governs every session on every machine. Change its behavior in
`dev-setup/install-standards.sh` and verify it with `dev-setup/tests/install-standards.bats`.

**To change the standards, edit `dev-setup/standards/`** and rerun this step on each machine.
The marker wrapper is what lets a rerun replace the old block.

### 4. Register the `dev-skills` plugin (local marketplace)

The `dev-skills` plugin (`phase-workflow`, `design-review`, `external-review`) is a repo at
`Code/Plugins/dev-skills` that carries its own `.claude-plugin/marketplace.json`.

**Gotcha:** `/plugin marketplace add` **cannot parse the Drive path** — "My Drive" has a space, the slash-command parser doesn't honor quotes, and it falls back to treating the arg as a GitHub `owner/repo`. So point it at a **space-free symlink** instead:

```bash
CODE_ROOT="$(dirname -- "$(cd "$HOME/.claude/skills" && pwd -P)")"
bash "$CODE_ROOT/dev-setup/install-link.sh" "$CODE_ROOT/Plugins/dev-skills" "$HOME/.claude/dev-skills" || exit 1
```

Then in Claude Code, using the **literal absolute path** (no quotes, no spaces, and not `~` — the slash command won't expand it):

```text
/plugin marketplace add /Users/<you>/.claude/dev-skills
/plugin install dev-skills@dev-skills
```

**Remove the old `localclaude` registration if this machine has one**, so its skills do not load twice:

```text
/plugin uninstall localclaude@localclaude-marketplace
/plugin marketplace remove localclaude-marketplace
```

Then delete the `~/.claude/localclaude-plugins` symlink once nothing names it.

`enabledPlugins` is written to this machine's `settings.json` (not synced), so each machine enables independently. Check it without printing the file.

### 5. Tell the user to fully restart

Config (and plugin enablement) is read at **process start**. In the VS Code extension each chat tab is a long-lived `claude` process; "Developer: Reload Window" only *resumes* it. The user must fully **quit (Cmd+Q) and reopen** for changes to take effect. (CLI: start a new `claude` invocation.)

### 6. Confirm and point to the reference

First run the health check, which reads and changes nothing, and report each line it prints:

```bash
[ -d "$HOME/.claude/skills/" ] || echo "dangling: ~/.claude/skills does not lead to a folder; rerun dev-setup/bootstrap.sh"
if [ -f "$HOME/.claude/claude-backup.dest" ]; then
  dest="$(grep -v '^#' "$HOME/.claude/claude-backup.dest" | head -n 1)"
  [ -d "$dest" ] || echo "stale: claude-backup.dest names $dest, which is not a folder; rerun /claude-backup"
fi
```

Report what was added/merged and which skills now load, then point at `REFERENCE.md`. If step 2c
found an empty list, end the report by saying that no private folders are blocked on this
machine. If it found no list, say instead that the earlier deny rules are kept and their
coverage was not checked.

## Quick reference

- Commands already judged safe → allowlisted (no prompt). Most are read-only; the formatters and test runners are the deliberate exceptions. Everything else still prompts, by design.
- Always double-quote paths; never `My\ Drive`. Prefer absolute paths over `cd "…" && relative`.
- Loose skills (drawio, and each setup skill) load via the `~/.claude/skills` symlink that `dev-setup/bootstrap.sh` makes; the `dev-skills` plugin loads via the marketplace in step 4. Both derive from the one `Code` root.
- Context-heavy plugins (huggingface-skills, firebase, mcp-server-dev, feature-dev, code-simplifier) default OFF per step 2b — re-enable per session when needed.
