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
#
# The work is in blocked_folders.py beside this script. It only adds rules, never removes one. Beside
# settings.json it keeps blocked-folders.rules, the rules it has added, used only to count those
# left by folders no longer listed (another settings file gets its own, named after it), a
# private .blocked-folders.staging folder, and blocked-folders.lock, which every run in the folder
# takes. If settings.json changes while it runs, it starts again from the new content, up to three
# times. Its output names a folder by its list line, never its path.
#
# Exit 0 done; 1 an input is unusable (nothing changed), or the settings were written but the
# record was not (rerun); 2 no list; 3 the settings file kept changing (nothing changed, rerun);
# 64 usage.

set -euo pipefail

list="${XDG_CONFIG_HOME:-$HOME/.config}/dev-setup/blocked-folders"
settings="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json"
usage() { echo "usage: blocked-folders.sh [--list FILE] [--settings FILE]" >&2; exit 64; }
while [ $# -gt 0 ]; do
  case "$1" in
    --list) [ -n "${2:-}" ] || usage; list="$2"; shift 2 ;;
    --settings) [ -n "${2:-}" ] || usage; settings="$2"; shift 2 ;;
    *) usage ;;
  esac
done

# The script's own folder, through the links bootstrap makes, so the module beside it is found.
# CDPATH is cleared: on a relative invocation it would send cd to another folder.
here="$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
exec python3 -I "$here/blocked_folders.py" "$list" "$settings"
