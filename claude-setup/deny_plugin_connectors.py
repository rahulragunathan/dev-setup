"""Deny the MCP servers of claude.ai-synced plugins in settings.json.

Run by deny-plugin-connectors.sh as `python3 deny_plugin_connectors.py SETTINGS SYNCED PLUGIN...`;
see that script for the exit codes.
"""
import glob, json, os, sys, tempfile


def checkpoint(stage):
    """A named point in a run. Does nothing; a test harness replaces it to act at that point."""


def main(argv):
    settings, synced, plugins = argv[0], argv[1], argv[2:]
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
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
