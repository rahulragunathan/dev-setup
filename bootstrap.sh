#!/usr/bin/env bash
# First step on a new machine: make the skills loadable by Claude Code and Codex, and install
# the tools every skill assumes. Tool configuration belongs to each tool's setup skill; claude-setup
# lives in this repo and is linked into Skills from here.
set -uo pipefail
HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
CODE_ROOT="${CODE_ROOT:-$(dirname -- "$HERE")}"
SKILLS="$CODE_ROOT/Skills"
[ -d "$SKILLS" ] || { echo "NO SKILLS FOLDER: $SKILLS" >&2; exit 1; }
# claude-setup lives here. A real folder in its place is the retired claude-setup repo:
# install-link.sh would keep it as claude-setup.local.bak, whose SKILL.md loads as a second copy.
if [ -d "$SKILLS/claude-setup" ] && [ ! -L "$SKILLS/claude-setup" ]; then
  echo "MOVE Skills/claude-setup OUT OF Skills FIRST: it is the retired repo; claude-setup now lives in dev-setup" >&2
  exit 1
fi

# Claude Code loads every top-level folder under ~/.claude/skills, so one link covers them all.
bash "$HERE/install-link.sh" "$SKILLS" "$HOME/.claude/skills" || exit 1

# Into Skills, not ~/.claude/skills, so the Codex links below pick it up too.
bash "$HERE/install-link.sh" "$HERE/claude-setup" "$SKILLS/claude-setup" || exit 1

# Codex keeps its own .system folder in its skills directory, so each skill gets its own link.
# Which directory Codex reads is confirmed when its setup is added here; until then the caller names it.
if [ -n "${CODEX_SKILLS_DIR:-}" ]; then
  for d in "$SKILLS"/*/; do
    [ -f "$d/SKILL.md" ] || continue
    bash "$HERE/install-link.sh" "$d" "$CODEX_SKILLS_DIR/$(basename -- "$d")" || exit 1
  done
else
  echo "CODEX_SKILLS_DIR not set — skipping Codex skill links"
fi

for pair in markdownlint-cli2:markdownlint-cli2 bats:bats-core gh:gh osv-scanner:osv-scanner; do
  command -v "${pair%%:*}" >/dev/null 2>&1 && continue
  brew install "${pair#*:}" || { echo "INSTALL FAILED: ${pair#*:}" >&2; exit 1; }
done

# dev-skills' dependency scan needs osv-scanner v2, which added `scan source`.
if ! command -v osv-scanner >/dev/null 2>&1; then
  echo "osv-scanner is not on PATH after install — check brew's output" >&2
elif ! osv-scanner scan source --help >/dev/null 2>&1; then
  echo "osv-scanner is older than v2 — run: brew upgrade osv-scanner" >&2
fi

[ -e "$HOME/.markdownlint.jsonc" ] || cp "$HERE/markdownlint.jsonc" "$HOME/.markdownlint.jsonc" || exit 1

# GitHub refuses a push whose commits carry the private email, so every repository whose origin
# is on this account commits with its noreply address, whatever the global email is: scripts
# that commit on their own, such as phase-workflow's record-reset.sh, included.
NOREPLY_FILE="$HOME/.gitconfig-github-noreply"
git config --file "$NOREPLY_FILE" user.email 13843999+rahulragunathan@users.noreply.github.com || exit 1
for url in 'git@github.com:rahulragunathan/**' 'https://github.com/rahulragunathan/**'; do
  git config --global "includeIf.hasconfig:remote.*.url:$url.path" "$NOREPLY_FILE" || exit 1
done
echo "bootstrap done — restart Claude Code and Codex, then run /claude-setup"
