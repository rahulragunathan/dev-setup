#!/usr/bin/env bash
# set-auto-updates.sh — turn on Claude Code's background auto-updates in ~/.claude.json.
#
#   bash set-auto-updates.sh
#
# ~/.claude.json holds account tokens and per-project state, so this sets the one top-level key
# and never prints the file. The work is in set_auto_updates.py beside this script.
#
# Exit 0 done or already on; 1 the file is not a JSON object or cannot be replaced (nothing
# changed); 2 no ~/.claude.json yet (start Claude Code once, then rerun); 3 the file changed
# while this ran (nothing changed, rerun).

set -euo pipefail
[ $# -eq 0 ] || { echo "usage: set-auto-updates.sh" >&2; exit 64; }

# The script's own folder, through the links bootstrap makes, so the module beside it is found.
here="$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
exec python3 -I "$here/set_auto_updates.py" "$HOME/.claude.json"
