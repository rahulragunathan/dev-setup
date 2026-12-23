---
name: claude-setup
description: Set up or refresh Claude Code configuration on a machine — settings allowlist and denylist, deny rules for this machine's private folders, the global standards in ~/.claude/CLAUDE.md as a managed block (and in cloud sessions), and moving plugins to the claude.ai account. Use when configuring a new machine, updating the standards, or cutting down permission prompts. It lives in dev-setup; run dev-setup's bootstrap.sh first, which links the skills, this one included, and installs the shared tools.
---

# claude-setup

Bootstrap a machine's Claude Code config with the user's preferred conventions:

- A **fewer-prompts allowlist** + **destructive-command denylist** in `~/.claude/settings.json`, plus deny rules for the private folders this machine lists (step 2c). **It is not a security boundary and must not be described as one:** `cat`/`echo` redirection writes, formatters have fix modes, and `pytest` executes arbitrary project code. It is a list of commands already judged safe, so they stop prompting. Adding argument-level criteria would re-attempt the impossible — a prefix rule cannot inspect arguments.
- The user's **complete global standards** in `~/.claude/CLAUDE.md` (shell/path rules that stop spurious permission prompts on cloud-synced "My Drive" paths, git conventions, and the TDD + phase-workflow development process), carried in a **managed block** so a re-run reconciles a stale file up to the current standard.
- **Plugins from the claude.ai account.** `dev-skills`, `drawio` and `superpowers` are added once on the account, which syncs them to every machine and cloud session and updates them after each release; step 4 retires the local installs earlier setups made.
- **The standards and gitleaks in cloud sessions**, through a setup script for each cloud environment (step 4b).

This skill lives in `dev-setup/claude-setup/`. `dev-setup/bootstrap.sh` runs first: it links `~/.claude/skills` to `Code/Skills`, links `Skills/claude-setup` to this folder, and installs markdownlint, `bats`, `gh` and `osv-scanner`. The transcript backup is `claude-backup`'s, and runs separately.

Its write footprint is `~/.claude/` and the top-level `~/.claude.json`; step 4 removes the old `~/.claude/dev-skills` link. It does **not** touch `~/.zshrc` or any editor configuration. Idempotent — safe to re-run,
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

`~/.claude`. All paths below are under it.

### 2. Merge `~/.claude/settings.json` permissions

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
- **Check each repo's GitHub settings at session start.** Merge this entry into the file, keeping
  every other hook. If a `SessionStart` hook already runs `repo-policy-hook.sh`, leave it as it is:

  ```json
  {"hooks": {"SessionStart": [{"matcher": "startup|resume", "hooks": [
    {"type": "command", "async": true,
     "command": "bash \"$HOME/.claude/skills/claude-setup/repo-policy-hook.sh\""}]}]}}
  ```

  It runs `dev-setup/repo-policies.sh --check` in the background on the user's own GitHub repos.
  When something differs, Claude mentions it in its next response and offers the fix. A repo that
  follows the policies is checked again after a week. Cloud sessions do not run it.
- **Deny the claude.ai-synced plugins' unused connectors.** Account plugins such as `data`,
  `design`, `engineering`, `product-management` and `productivity` bring connectors to services
  this user does not sign in to, and each fails at every start. Keep the plugins' skills and deny
  their connectors, keeping only the plugins whose connector you use:

  ```bash
  bash "$HOME/.claude/skills/claude-setup/deny-plugin-connectors.sh" --keep pdf-viewer
  ```

  It reads the synced plugins from `claude plugin list --json`, and every server each one
  declares (in `.mcp.json`, with or without the `mcpServers` wrapper, or in `plugin.json`), and
  merges `plugin:<plugin>:<server>` names into `deniedMcpServers`, keeping any entries already
  there. `pdf-viewer`'s viewer exists only as a plugin connector; Canva's and Raindrop's plugin
  connectors duplicate the standalone claude.ai connectors, which are separate servers and never
  touched. `--keep` adds no deny and removes none: an earlier deny on a kept plugin is reported.
  The `/mcp` toggle cannot do this: it is saved per project in `~/.claude.json`. Exit 3 means
  another program changed `settings.json` on each of three tries; nothing changed, so rerun.

  **It is a snapshot.** Run it again after step 4, once the account's plugins have synced, and
  after adding a plugin on the account, on each Mac. A server an account plugin gains in an
  update fails at start until the next run. It covers this Mac only: cloud sessions start the
  same connectors, and they fail there too, which costs startup noise, not access.
- **Validate after writing**, without printing the file: `python3 -I -c 'import json,os; json.load(open(os.path.expanduser("~/.claude/settings.json")))' && echo valid`. Malformed JSON silently disables **all** settings in the file.

### 2b. Remove stale artifacts

Plugins are no longer switched off here: they come from the account, and one this user does not
use is simply not installed (step 4 uninstalls the ones earlier setups left switched off).

**Canonical stale-artifact removal list** — delete if present (use `rm` without `-f`, per the delete conventions):

- The retired `claude-toggle-backend` skill's state files: `~/.claude/local-backend`,
  `llama-server.log`, `llama-server.model`, `llama-server.pid`, `llama-server.port`,
  `llama-last-model`, `mlx-server.log`, `mlx-server.model`, `mlx-server.pid`, `mlx-server.port` and
  `mlx-last-model`, all under `~/.claude/`. Nothing reads them since that skill was archived.
- `~/.claude/commands/use-anthropic.md`, `~/.claude/commands/use-ollama.md` — obsolete; their `cp settings.*.json → settings.json` would clobber the allowlist/hooks, and the source files they copy no longer exist.

**Background auto-updates ON** — the user's standard. A legacy `autoUpdates: false` in `~/.claude.json` leaves the install silently going stale. That file holds account tokens and machine state, so **never open, print or edit it by hand**; the helper sets the one key, keeps the rest, and prints only its result:

```bash
bash "$HOME/.claude/skills/claude-setup/set-auto-updates.sh"
```

Exit 0 is done or already on; 1 means the file is not a JSON object or could not be replaced, and nothing changed (tell the user; do not open it); 2 means Claude Code has not written the file yet; 3 means the file changed while it ran, so rerun.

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

The script gives each listed folder a `Read` and an `Edit` deny rule, and on a rerun replaces only
the rules it wrote before, which it records in `~/.claude/blocked-folders.rules`. Report its output
to the user as it is, including any `missing folder:` line (still blocked, since Drive may not
have synced it yet) and any `warning:` line. The output names a folder by its line in the list,
never by its path. **Never open the list** to say which folder a line means: the user can look it
up, and this skill must not put its paths in the transcript. Claude Code itself still can: in auto
mode it may quote the deny rules, paths included, to the model.

- **Exit 2 (`not set up: no list at …`) means there is no list, so nothing changed.** Deny rules
  from an earlier run stay in place, and whether they still cover the user's folders is not
  known. Deleting the list by accident never unblocks a folder.
- **The empty-list warning means no folder is blocked on this machine.**
- Say which of the two it was, prominently, here and again in step 6's report, with the list's
  path and format.
- **Exit 1.** The message says which of these it is; all but the last change nothing:
  - `settings.json` is not valid JSON, has no usable `permissions.deny` list, or is not a regular
    file. Fix it without printing it, validate with the quiet check from step 2 (`json.load`, then
    `valid`), and rerun.
  - The list or the ownership record is unusable: not UTF-8, or a record line the script never
    writes. Tell the user; do not open either file.
  - The list, settings and record name the same file, or a file operation failed. Tell the user.
  - `the settings file was updated, but the ownership record could not be written`. The rules are
    in place but unrecorded, so a later run will not remove them; rerun the step.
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
bash "$CODE_ROOT/dev-setup/install-standards.sh" "$CODE_ROOT/dev-setup/standards/core.md" "$CODE_ROOT/dev-setup/standards/claude.md"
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

### 4. Plugins come from the claude.ai account

The plugins live on the user's claude.ai account, which syncs them to every machine, Cowork and
cloud sessions, and updates them after each release. Nothing is installed per machine.

1. **On claude.ai, once per account:** Customize → Plugins → Add marketplace, add
   `rahulragunathan/dev-skills` and `rahulragunathan/drawio` with **Sync automatically** on, and
   install `dev-skills` and `drawio`; install `superpowers` from the directory. Ask the user to do
   this; it is their account.
2. **Retire what earlier setups installed locally**, once the account's copies are on this
   machine. Start with a dry run and show the user its plan:

   ```bash
   bash "$HOME/.claude/skills/claude-setup/retire-local-plugins.sh" --dry-run
   ```

   It refuses, changing nothing, until `dev-skills`, `drawio` and `superpowers` from the account
   are listed and on disk (a signed-in session downloads them at start), and while the account's
   `superpowers` comes from another repository than the local one. It removes only what setup
   made: the `dev-skills` directory marketplace at `~/.claude/dev-skills` and that link, a legacy
   `localclaude` registration, and the `claude-plugins-official` plugins installed at user scope
   and switched off, plus the local `superpowers`. An enabled plugin is kept and reported. Once
   the user agrees, run it without `--dry-run`, then rerun step 2's connector command, since the
   account's plugins are now the synced ones.
3. **Check after a full restart** (step 5): `/dev-skills:phase-workflow`,
   `/drawio:create-diagram` and a `superpowers` skill load, and `claude plugin list` shows them as
   `@synced`. If the user uploaded a `drawio` skill under claude.ai → Customize → Skills, remove it
   once `/drawio:create-diagram` works in Cowork.

**Unreleased skill text** loads from a checkout for one session: `claude --plugin-dir <checkout>`.
A machine without a claude.ai login (an API key setup) uses the command line instead, `claude
plugin marketplace add rahulragunathan/<repo>` and `claude plugin install <name>@<name>`, and
turns auto-update on for each marketplace in `/plugin`.

### 4b. The standards and gitleaks in cloud sessions

A cloud environment has no `~/.claude/CLAUDE.md` and no gitleaks. Give the user this script to
paste into each cloud environment's **Setup script** field (claude.ai/code, or the Desktop app's
environment selector under Cloud). Each half runs in its own subshell, so it can follow an
existing setup script. Both need github.com, which the default network level allows.

- **gitleaks** is installed from a pinned release after its checksum matches. Git then takes
  every repo's hooks from its `.githooks/` folder and ignores `.git/hooks`. That includes a repo
  someone else wrote, whose hooks can run as soon as it is cloned (KI-34). The setting is global
  because the script cannot count on the repo being cloned yet. If the install fails, the script
  warns and leaves the hook off, since the hook blocks every commit without gitleaks.
- **The standards** come from the public dev-setup repository as data, and nothing in it is run.
  They replace `~/.claude/CLAUDE.md`, which a fresh cloud VM does not have. This half stays last:
  the script's exit status is its last command's, so a failed fetch still shows.

```bash
# fence: cloud-gitleaks
# Chained with &&, because `set -e` has no effect in a subshell followed by ||.
( V=8.30.1; D="$(mktemp -d)" && trap 'rm -rf "$D"' EXIT &&
  curl -fsSL --retry 3 -o "$D/gitleaks.tgz" "https://github.com/gitleaks/gitleaks/releases/download/v$V/gitleaks_${V}_linux_x64.tar.gz" &&
  echo "551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb  $D/gitleaks.tgz" | sha256sum --check --quiet - &&
  tar -xzf "$D/gitleaks.tgz" -C "$D" gitleaks &&
  install -m 755 "$D/gitleaks" /usr/local/bin/gitleaks &&
  git config --global core.hooksPath .githooks
) || echo "gitleaks was not set up; commits here are not scanned until they are pushed" >&2

# fence: cloud-standards
( set -eu; export GIT_TERMINAL_PROMPT=0; D="$(mktemp -d)"; N="$HOME/.claude/.CLAUDE.md.new"
  trap 'rm -rf "$D" "$N"' EXIT
  git clone --quiet --bare --depth 1 https://github.com/rahulragunathan/dev-setup "$D/r"
  for f in standards/core.md standards/claude.md; do
    [ "$(git -C "$D/r" ls-tree HEAD "$f" | cut -c1-6)" = 100644 ] || { echo "not a file: $f" >&2; exit 1; }
  done
  mkdir -p ~/.claude
  # Written beside the target, so the rename is atomic even when /tmp is another filesystem.
  { printf '<!-- dev-setup %s -->\n' "$(git -C "$D/r" rev-parse --short HEAD)"
    git -C "$D/r" show HEAD:standards/core.md HEAD:standards/claude.md; } > "$N"
  mv "$N" ~/.claude/CLAUDE.md )
```

- **Check** in a fresh cloud session: `/context` lists `/root/.claude/CLAUDE.md` under Memory
  files, and its first line names the commit on dev-setup's `main`. `gitleaks version` prints
  8.30.1, and `git config --global core.hooksPath` prints `.githooks`.
- **Refresh:** the environment runs the script again when the script or its network settings
  change, or when its cache expires after about two days; a running or restored VM keeps the
  copy it has. Saving identical text is not a documented refresh.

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
- Loose skills (each setup skill) load via the `~/.claude/skills` symlink that `dev-setup/bootstrap.sh` makes; the plugins (`dev-skills`, `drawio`, `superpowers`) come from the claude.ai account (step 4).
- A plugin not used is not installed; install one on the account when it is needed.
