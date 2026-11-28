#!/usr/bin/env bash
# retire-local-plugins.sh — move this machine from local plugin installs to the account's.
#
#   bash retire-local-plugins.sh [--dry-run]
#
# Plugins come from the claude.ai account, which syncs them to every machine. This removes what
# earlier setups installed locally, and only once the account's copies are here: the dev-skills
# directory marketplace and its ~/.claude/dev-skills link, a legacy localclaude registration,
# and the claude-plugins-official plugins installed at user scope and switched off, plus the
# local superpowers once the account's copy is from the same repository. An enabled plugin is
# kept and reported. --dry-run prints what it would do and changes nothing.
#
# The work is in retire_local_plugins.py beside this script.
#
# Exit 0 done (or nothing to do); 1 an account copy is missing, a listing cannot be read, or a
# CLI call failed (it stops there); 64 usage.

set -euo pipefail

config="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
here="$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
exec python3 -I "$here/retire_local_plugins.py" "$config" "$@"
