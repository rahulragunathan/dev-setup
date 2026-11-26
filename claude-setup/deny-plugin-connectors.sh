#!/usr/bin/env bash
# deny-plugin-connectors.sh — keep a claude.ai-synced plugin's skills, but block its connectors.
#
#   bash deny-plugin-connectors.sh <plugin>...
#
# Each named plugin's servers go into deniedMcpServers in ~/.claude/settings.json, by their
# plugin:<plugin>:<server> names. CLAUDE_CONFIG_DIR moves ~/.claude, as in blocked-folders.sh. The /mcp toggle cannot do this: it is saved per project.
# Several plugins declare the same service, and Claude Code shows one copy of it, so every
# plugin's copy is denied; denying only the visible one just exposes the next.
#
# The work is in deny_plugin_connectors.py beside this script. If settings.json changes while it
# runs, it starts again from the new content, up to three times.
#
# Exit 0 done; 1 settings.json missing, not JSON, or the wrong shape (left unchanged); 3 it kept
# changing (left unchanged, rerun); 64 usage, including a plugin name that is not a plain name.

set -euo pipefail

[ "$#" -gt 0 ] || { echo "usage: deny-plugin-connectors.sh <plugin>..." >&2; exit 64; }

config="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
# The script's own folder, through the links bootstrap makes, so the module beside it is found.
# CDPATH is cleared: on a relative invocation it would send cd to another folder.
here="$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
exec python3 -I "$here/deny_plugin_connectors.py" "$config/settings.json" "$config/plugins/synced" "$@"
