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
# Exit 0 done, 1 settings.json unreadable or not JSON (left unchanged).

set -euo pipefail

[ "$#" -gt 0 ] || { echo "usage: deny-plugin-connectors.sh <plugin>..." >&2; exit 64; }

config="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
python3 - "$config/settings.json" "$config/plugins/synced" "$@" <<'PY'
import glob, json, os, sys, tempfile

settings, synced, plugins = sys.argv[1], sys.argv[2], sys.argv[3:]
try:
    with open(settings) as f:
        data = json.load(f)
    if not isinstance(data, dict):
        raise ValueError("not an object")
except (OSError, ValueError) as e:
    print(f"refused: {settings} is not valid JSON ({e}); fix it and rerun", file=sys.stderr)
    sys.exit(1)

denied = data.setdefault("deniedMcpServers", [])
added = 0
for plugin in plugins:
    # Synced folders are named <plugin> or <plugin>~<revision>, under one folder per account.
    files = (glob.glob(os.path.join(synced, "*", plugin, ".mcp.json"))
             + glob.glob(os.path.join(synced, "*", plugin + "~*", ".mcp.json")))
    if not files:
        print(f"not synced here: {plugin}")
        continue
    for path in files:
        with open(path) as f:
            servers = json.load(f)
        for name in sorted(servers.get("mcpServers", {})):
            entry = {"serverName": f"plugin:{plugin}:{name}"}
            if entry not in denied:
                denied.append(entry)
                added += 1

if added:
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(settings), prefix=".settings.")
    with os.fdopen(fd, "w") as f:
        json.dump(data, f, indent=2)
        f.write("\n")
    os.replace(tmp, settings)
print(f"ok: {added} connectors added to deniedMcpServers, {len(denied)} in all")
PY
