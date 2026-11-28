"""Deny the MCP servers of claude.ai-synced plugins in settings.json.

Run by deny-plugin-connectors.sh as
`python3 -I deny_plugin_connectors.py SETTINGS SYNCED [--keep PLUGIN]...`; it reads the synced
plugins from `claude plugin list --json`. See that script for the exit codes.
"""
import contextlib
import json
import os
import re
import stat
import subprocess
import sys
import tempfile

# A plugin name is one literal path component: no separator, no glob syntax, not . or ..,
# since it must start with a letter or digit.
PLUGIN_NAME = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]*")
# A settings file that keeps changing is left alone after this many tries.
ATTEMPTS = 3


class Refused(Exception):
    """Stop the run with an exit code and a message; the caller prints it."""

    def __init__(self, code, message):
        super().__init__(message)
        self.code = code


def checkpoint(stage):
    """A named point in a run. Does nothing; a test harness replaces it to act at that point."""


def read_settings(settings_path):
    """Return (bytes, parsed settings); refuses a missing, invalid or wrong-shaped file."""
    try:
        with open(settings_path, "rb") as f:
            snapshot = f.read()
        data = json.loads(snapshot.decode("utf-8"))
    except (OSError, ValueError):
        raise Refused(1, "refused: the settings file is missing or not valid JSON; fix it and rerun")
    if not isinstance(data, dict):
        raise Refused(1, "refused: the settings file is not a JSON object; fix it and rerun")
    if not isinstance(data.setdefault("deniedMcpServers", []), list):
        raise Refused(1, "refused: the settings file has no usable deniedMcpServers list; fix it "
                         "and rerun")
    return snapshot, data


def current_bytes(path):
    """The file's bytes now, or None if it is absent: what the snapshot is compared with."""
    try:
        with open(path, "rb") as f:
            return f.read()
    except FileNotFoundError:
        return None


def inventory():
    """Return [(plugin, install path)] for every synced plugin in `claude plugin list --json`.
    A failed listing is refused, never read as an empty one."""
    try:
        run = subprocess.run(["claude", "plugin", "list", "--json"], capture_output=True,
                             text=True, stdin=subprocess.DEVNULL)
        if run.returncode != 0:
            raise ValueError
        items = json.loads(run.stdout)
        if not isinstance(items, list):
            raise ValueError
        return [(item["id"][: -len("@synced")], item.get("installPath") or "") for item in items
                if isinstance(item, dict) and item.get("scope") == "synced"
                and str(item.get("id", "")).endswith("@synced")]
    except (OSError, ValueError, KeyError, TypeError):
        raise Refused(1, "refused: cannot read the plugin list (claude plugin list --json failed "
                         "or gave no list); nothing changed")


def server_map(data):
    """The server names in a server map, with or without the mcpServers wrapper (KI-17)."""
    if isinstance(data, dict) and "mcpServers" in data:
        data = data["mcpServers"]
    if not isinstance(data, dict) or not all(isinstance(v, dict) for v in data.values()):
        raise ValueError("not a server map")
    return sorted(data)


def inside(root, path):
    return os.path.commonpath([root, os.path.realpath(path)]) == root


def servers_of(plugin, folder):
    """Return (server names, warnings). Reads .mcp.json and plugin.json's mcpServers, which may be
    a server map, a file path, or a list of either. A file outside the plugin's folder refuses."""
    names, warnings = [], []

    def read(path):
        if not inside(folder, path):
            raise Refused(1, f"refused: plugin {plugin} names a server file outside its own "
                             f"folder; nothing changed")
        with open(path, encoding="utf-8") as f:
            return json.load(f)

    def declared(value):
        for item in value if isinstance(value, list) else [value]:
            names.extend(server_map(read(os.path.join(folder, item)) if isinstance(item, str)
                                    else item))

    def each(path, servers_of_file):
        if not os.path.isfile(path):
            return
        try:
            declared(servers_of_file(read(path)))
        except (OSError, ValueError, AttributeError, TypeError):
            warnings.append(f"warning: skipped a malformed manifest for {plugin}")

    each(os.path.join(folder, ".mcp.json"), lambda data: data)
    for manifest in (".claude-plugin/plugin.json", "plugin.json"):
        each(os.path.join(folder, manifest), lambda data: data.get("mcpServers", []))
    return sorted(set(names)), warnings


def publish(settings_path, snapshot, data):
    """Replace the settings file with data if it still holds snapshot. Returns False if it changed."""
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(settings_path) or ".", prefix=".settings.")
    try:
        # mkstemp makes the file 0600; the replacement keeps the mode of the file it replaces.
        os.fchmod(fd, stat.S_IMODE(os.stat(settings_path).st_mode))
        with os.fdopen(fd, "wb") as f:
            f.write(data)
        checkpoint("before-compare")
        if current_bytes(settings_path) != snapshot:
            return False
        os.replace(tmp, settings_path)
        return True
    finally:
        with contextlib.suppress(FileNotFoundError):
            os.unlink(tmp)


def parse(args):
    """The --keep plugins; anything else is a usage error."""
    keep, rest = [], list(args)
    while rest:
        flag = rest.pop(0)
        if flag != "--keep" or not rest:
            raise Refused(64, "usage: deny-plugin-connectors.sh [--keep <plugin>]...")
        plugin = rest.pop(0)
        if not PLUGIN_NAME.fullmatch(plugin):
            raise Refused(64, f"usage: deny-plugin-connectors.sh [--keep <plugin>]... (not a "
                              f"plain plugin name: {plugin})")
        keep.append(plugin)
    return keep


def run(settings_path, synced, args):
    keep = parse(args)
    plugins = inventory()
    # Resolved once, so a linked settings file is written through instead of replaced by a file.
    settings_path = os.path.realpath(settings_path)
    root = os.path.realpath(synced)
    names = {plugin for plugin, _ in plugins}
    for plugin in keep:
        if plugin not in names:
            print(f"warning: --keep {plugin} names no synced plugin")
    # The manifests are read once and reported once; only the settings file can change mid-run.
    entries, kept = [], []
    for plugin, path in plugins:
        if not PLUGIN_NAME.fullmatch(plugin):
            print(f"warning: skipped a synced plugin with an unusual name: {plugin}")
            continue
        if not path:
            # Listed but not loaded: a local plugin of the same name takes precedence.
            print(f"warning: skipped {plugin}: no copy on disk (a local install of that name "
                  f"takes precedence)")
            continue
        folder = os.path.realpath(path)
        if not inside(root, folder):
            print(f"warning: skipped a plugin outside the synced folder: {plugin}")
            continue
        servers, warnings = servers_of(plugin, folder)
        for line in warnings:
            print(line)
        for name in servers:
            entry = {"serverName": f"plugin:{plugin}:{name}"}
            target = kept if plugin in keep else entries
            # A plugin the CLI lists twice must not be denied twice.
            if entry not in target:
                target.append(entry)

    for _ in range(ATTEMPTS):
        snapshot, data = read_settings(settings_path)
        denied = data["deniedMcpServers"]
        new = [e for e in entries if e not in denied]
        held = [e["serverName"] for e in kept if e in denied]
        if not new:
            break
        denied.extend(new)
        if publish(settings_path, snapshot, (json.dumps(data, indent=2) + "\n").encode("utf-8")):
            break
    else:
        raise Refused(3, "refused: the settings file changed while running; nothing changed, rerun")
    for name in held:
        print(f"note: {name} is denied from an earlier run; kept, since --keep adds no deny "
              f"and removes none")
    print(f"ok: {len(new)} connectors added to deniedMcpServers, {len(denied)} in all")
    return 0


def main(argv):
    try:
        return run(argv[0], argv[1], argv[2:])
    except Refused as refusal:
        print(refusal, file=sys.stderr)
        return refusal.code
    except OSError as e:
        print(f"refused: a file operation failed ({e.strerror}); nothing more was changed",
              file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
