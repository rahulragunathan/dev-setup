"""Deny the MCP servers of claude.ai-synced plugins in settings.json.

Run by deny-plugin-connectors.sh as
`python3 -I deny_plugin_connectors.py SETTINGS SYNCED PLUGIN...`; see that script for the exit
codes.
"""
import contextlib
import glob
import json
import os
import re
import stat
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


def servers_of(synced, plugin):
    """Return (manifests found, server names they declare, warnings about the ones skipped)."""
    root = os.path.realpath(synced)
    # Synced folders are named <plugin> or <plugin>~<revision>, under one folder per account.
    files = (glob.glob(os.path.join(glob.escape(synced), "*", plugin, ".mcp.json"))
             + glob.glob(os.path.join(glob.escape(synced), "*", plugin + "~*", ".mcp.json")))
    names, warnings = [], []
    for path in sorted(files):
        if os.path.commonpath([root, os.path.realpath(path)]) != root:
            warnings.append(f"warning: skipped a manifest outside the synced folder for {plugin}")
            continue
        try:
            with open(path, encoding="utf-8") as f:
                servers = json.load(f).get("mcpServers")
            if not isinstance(servers, dict):
                raise ValueError("no mcpServers object")
        except (OSError, ValueError, AttributeError):
            warnings.append(f"warning: skipped a malformed manifest for {plugin}")
            continue
        names.extend(sorted(servers))
    return files, names, warnings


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


def run(settings_path, synced, plugins):
    for plugin in plugins:
        if not PLUGIN_NAME.fullmatch(plugin):
            raise Refused(64, f"usage: deny-plugin-connectors.sh <plugin>... (not a plain plugin "
                              f"name: {plugin})")
    # Resolved once, so a linked settings file is written through instead of replaced by a file.
    settings_path = os.path.realpath(settings_path)
    # The manifests are read once and reported once; only the settings file can change mid-run.
    entries = []
    for plugin in plugins:
        files, names, warnings = servers_of(synced, plugin)
        for line in warnings:
            print(line)
        if not files:
            print(f"not synced here: {plugin}")
        for name in names:
            entry = {"serverName": f"plugin:{plugin}:{name}"}
            if entry not in entries:
                entries.append(entry)

    for _ in range(ATTEMPTS):
        snapshot, data = read_settings(settings_path)
        denied = data["deniedMcpServers"]
        new = [e for e in entries if e not in denied]
        if not new:
            break
        denied.extend(new)
        if publish(settings_path, snapshot, (json.dumps(data, indent=2) + "\n").encode("utf-8")):
            break
    else:
        raise Refused(3, "refused: the settings file changed while running; nothing changed, rerun")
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
