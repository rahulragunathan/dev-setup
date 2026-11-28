#!/usr/bin/env bash
# deny-plugin-connectors.sh — keep the claude.ai-synced plugins' skills, but block their connectors.
#
#   bash deny-plugin-connectors.sh [--keep <plugin>]...
#
# Every server of every synced plugin goes into deniedMcpServers in ~/.claude/settings.json, by
# its plugin:<plugin>:<server> name, except the plugins passed with --keep. The synced plugins
# come from `claude plugin list --json`. CLAUDE_CONFIG_DIR moves ~/.claude, as in
# blocked-folders.sh. The /mcp toggle cannot do this: it is saved per project.
# Several plugins declare the same service, and Claude Code shows one copy of it, so every
# plugin's copy is denied; denying only the visible one just exposes the next.
#
# It is a snapshot: rerun it after adding a plugin on the account. The work is in
# deny_plugin_connectors.py beside this script. If settings.json changes while it runs, it
# starts again from the new content, up to three times.
#
# Exit 0 done; 1 the plugin list cannot be read, a plugin names a server file outside its own
# folder, or settings.json is missing, not JSON, or the wrong shape (all left unchanged); 3 it
# kept changing (left unchanged, rerun); 64 usage, including a --keep that is not a plain name.

set -euo pipefail

config="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
# The script's own folder, through the links bootstrap makes, so the module beside it is found.
# CDPATH is cleared: on a relative invocation it would send cd to another folder.
here="$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
# Read whole first, so a failed listing is never taken for an empty one.
inventory="$(claude plugin list --json)" \
  || { echo "refused: cannot read the plugin list (claude plugin list --json failed); nothing changed" >&2; exit 1; }
printf '%s' "$inventory" \
  | python3 -I "$here/deny_plugin_connectors.py" "$config/settings.json" "$config/plugins/synced" "$@"
