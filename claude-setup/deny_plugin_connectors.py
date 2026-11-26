"""Deny the MCP servers of claude.ai-synced plugins in settings.json.

Run by deny-plugin-connectors.sh as
`python3 -I deny_plugin_connectors.py SETTINGS SYNCED PLUGIN...`; see that script for the exit
codes.
"""
import contextlib
import decimal
import fcntl
import glob
import json
import math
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
# Temp files are named so a sweep can tell them from anything else in the folder.
TEMP_PREFIX = ".deny-plugin-connectors.tmp-"
TEMP_SUFFIX = ".partial"
# mkstemp fills in exactly eight characters from this set.
TEMP_NAME = re.compile(re.escape(TEMP_PREFIX) + r"[a-z0-9_]{8}" + re.escape(TEMP_SUFFIX))


class Refused(Exception):
    """Stop the run with an exit code and a message; the caller prints it."""

    def __init__(self, code, message):
        super().__init__(message)
        self.code = code


def checkpoint(stage):
    """A named point in a run. Does nothing; a test harness replaces it to act at that point."""


def strict_json(data):
    """Parse JSON that this script can write back unchanged; raise ValueError otherwise.

    A number must come back as the same value: no overflow, underflow or rounding.
    blocked_folders.py holds a copy of this parser; a fix to one belongs in both.
    """

    def no_duplicates(pairs):
        keys = [k for k, _ in pairs]
        if len(keys) != len(set(keys)):
            raise ValueError("duplicate key")
        return dict(pairs)

    def exact(text):
        number = float(text)
        if not math.isfinite(number) or decimal.Decimal(text) != decimal.Decimal(repr(number)):
            raise ValueError("number does not round-trip")
        return number

    def no_constant(name):
        raise ValueError(f"{name} is not JSON")

    try:
        return json.loads(data.decode("utf-8"), object_pairs_hook=no_duplicates,
                          parse_float=exact, parse_constant=no_constant)
    except RecursionError:
        raise ValueError("too deep")


def missing(entries, data):
    """The entries not yet in the settings' deniedMcpServers."""
    return [e for e in entries if e not in data["deniedMcpServers"]]


def read_regular(path):
    """Return (bytes, stat of the open file). Refuses anything not a regular file, checked before
    the open and again on the descriptor, so a FIFO never blocks."""
    if not os.path.isfile(path):
        raise FileNotFoundError(path)
    fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK)
    with os.fdopen(fd, "rb") as f:
        info = os.fstat(f.fileno())
        if not stat.S_ISREG(info.st_mode):
            raise FileNotFoundError(path)
        return f.read(), info


def read_settings(settings_path):
    """Return (bytes, parsed settings, stat of the file read); refuses a missing, invalid or
    wrong-shaped file."""
    if os.path.lexists(settings_path) and not os.path.isfile(settings_path):
        raise Refused(1, "refused: the settings file is not a regular file; fix it and rerun")
    try:
        snapshot, info = read_regular(settings_path)
        data = strict_json(snapshot)
    except (OSError, ValueError):
        raise Refused(1, "refused: the settings file is missing, not valid JSON, or holds JSON this "
                         "script cannot rewrite unchanged; fix it and rerun")
    if not isinstance(data, dict):
        raise Refused(1, "refused: the settings file is not a JSON object; fix it and rerun")
    if not isinstance(data.setdefault("deniedMcpServers", []), list):
        raise Refused(1, "refused: the settings file has no usable deniedMcpServers list; fix it "
                         "and rerun")
    return snapshot, data, info


def current_bytes(path):
    """The bytes of the file at the path now, or None if it is absent or was renamed away while
    it was read: what the snapshot is compared with."""
    try:
        data, info = read_regular(path)
        now = os.stat(path)
    except FileNotFoundError:
        return None
    return data if (now.st_dev, now.st_ino) == (info.st_dev, info.st_ino) else None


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
            # Read only, so held to plain JSON, not to the settings file's rewrite rules.
            text, _ = read_regular(path)
            servers = json.loads(text.decode("utf-8")).get("mcpServers")
            if not isinstance(servers, dict):
                raise ValueError("no mcpServers object")
        except (OSError, ValueError, AttributeError, RecursionError):
            warnings.append(f"warning: skipped a malformed manifest for {plugin}")
            continue
        names.extend(sorted(servers))
    return files, names, warnings


def sweep_stale_temps(directory, live):
    """Delete temp files a stopped run left; they hold a copy of the settings.

    Only this script makes files with that name, and the caller holds the lock. A live input that
    happens to match the name is never touched.
    """
    live = {os.path.realpath(p) for p in live}
    for name in os.listdir(directory):
        path = os.path.join(directory, name)
        if TEMP_NAME.fullmatch(name) and os.path.realpath(path) not in live:
            with contextlib.suppress(FileNotFoundError):
                os.unlink(path)


def publish(link, settings_path, snapshot, data, info):
    """Replace the settings file with data if it still holds snapshot. Returns False if it changed."""
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(settings_path) or ".", prefix=TEMP_PREFIX,
                               suffix=TEMP_SUFFIX)
    try:
        # mkstemp makes the file 0600 with the folder's group; the replacement keeps the
        # permission bits and group of the file it replaces, never setuid, setgid or sticky bits.
        os.fchmod(fd, stat.S_IMODE(info.st_mode) & 0o777)
        with contextlib.suppress(PermissionError):
            os.fchown(fd, -1, info.st_gid)
        with os.fdopen(fd, "wb") as f:
            f.write(data)
        checkpoint("before-compare")
        # The settings link must still lead to the same file, and it must still hold what was read.
        if os.path.realpath(link) != settings_path or current_bytes(settings_path) != snapshot:
            return False
        os.replace(tmp, settings_path)
        return True
    finally:
        with contextlib.suppress(FileNotFoundError):
            os.unlink(tmp)


def run(settings_path, synced, plugins):
    for position, plugin in enumerate(plugins, start=1):
        if not PLUGIN_NAME.fullmatch(plugin):
            # The argument is not echoed: it may be a path.
            raise Refused(64, "usage: deny-plugin-connectors.sh <plugin>... (argument "
                              f"{position} is not a plain plugin name)")
    # Resolved once, so a linked settings file is written through instead of replaced by a file.
    # The link itself is kept, so publish() can check it still leads to the same file.
    link, settings_path = settings_path, os.path.realpath(settings_path)
    directory = os.path.dirname(settings_path) or "."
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

    # A read-only look first: with nothing to add, the run needs no lock and writes nothing.
    _, data, _ = read_settings(settings_path)
    new, denied = missing(entries, data), data["deniedMcpServers"]
    if new:
        # The lock binds only runs of this script, so its sweep never deletes a live run's temp
        # file.
        lock_path = os.path.join(directory, "deny-plugin-connectors.lock")
        if os.path.lexists(lock_path) and not os.path.isfile(lock_path):
            raise Refused(1, "refused: the lock beside the settings file is not a regular file; "
                             "fix it and rerun")
        fd = os.open(lock_path, os.O_WRONLY | os.O_APPEND | os.O_CREAT | os.O_NONBLOCK, 0o600)
        with os.fdopen(fd, "a") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            sweep_stale_temps(directory, {link, settings_path})
            for _ in range(ATTEMPTS):
                snapshot, data, info = read_settings(settings_path)
                new, denied = missing(entries, data), data["deniedMcpServers"]
                if not new:
                    break
                denied.extend(new)
                text = json.dumps(data, indent=2, allow_nan=False) + "\n"
                if publish(link, settings_path, snapshot, text.encode("utf-8"), info):
                    break
            else:
                raise Refused(3, "refused: the settings file changed while running; nothing "
                                 "changed, rerun")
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
