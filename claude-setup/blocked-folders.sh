#!/usr/bin/env bash
# blocked-folders.sh — turn this machine's list of private folders into Claude Code deny rules.
#
#   bash blocked-folders.sh [--list FILE] [--settings FILE]
#
# The list is tool-neutral, so other agents' setup can read it too: one absolute folder path per
# line, with # comments and blank lines allowed. It lives outside Drive, so it never syncs between
# machines. Each folder gets a Read and an Edit deny rule in settings.json.
#
# The rules stop an agent stumbling into a folder. They are not a security boundary: see the
# "Private folders" section of REFERENCE.md for what they do not cover.

set -euo pipefail

list="${XDG_CONFIG_HOME:-$HOME/.config}/dev-setup/blocked-folders"
settings="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json"
while [ $# -gt 0 ]; do
  case "$1" in
    --list) list="${2:?--list needs a file}"; shift 2 ;;
    --settings) settings="${2:?--settings needs a file}"; shift 2 ;;
    *) echo "usage: blocked-folders.sh [--list FILE] [--settings FILE]" >&2; exit 64 ;;
  esac
done

# The script's own folder, through the links bootstrap makes, so the module beside it is found.
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
exec python3 -I "$here/blocked_folders.py" "$list" "$settings"
