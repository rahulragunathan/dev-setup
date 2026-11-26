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


class Changed(Exception):
    """The file changed while it was read; the attempt starts again."""


class Refused(Exception):
    """Stop the run with an exit code and a message; the caller prints it."""

    def __init__(self, code, message):
        super().__init__(message)
        self.code = code


def checkpoint(stage):
    """A named point in a run. Does nothing; a test harness replaces it to act at that point."""


def no_json_constant(name):
    """NaN and Infinity are not JSON, whatever Python's decoder accepts."""
    raise ValueError(f"{name} is not JSON")


def discard(path):
    with contextlib.suppress(FileNotFoundError):
        os.unlink(path)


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
        try:
            number = float(text)
            same = math.isfinite(number) and decimal.Decimal(text) == decimal.Decimal(repr(number))
        except decimal.InvalidOperation:
            same = False
        if not same:
            raise ValueError("number does not round-trip")
        return number

    try:
        return json.loads(data.decode("utf-8"), object_pairs_hook=no_duplicates,
                          parse_float=exact, parse_constant=no_json_constant)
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
        before = os.fstat(f.fileno())
        if not stat.S_ISREG(before.st_mode):
            raise FileNotFoundError(path)
        data = f.read()
        after = os.fstat(f.fileno())
    # A file edited in place while it was read gives no trustworthy bytes.
    if (before.st_mtime_ns, before.st_ctime_ns, before.st_size) != \
            (after.st_mtime_ns, after.st_ctime_ns, after.st_size):
        raise Changed()
    return data, after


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
    """The bytes of the file at the path now, or None if it is absent, was replaced, or changed
    while it was read: what the snapshot is compared with."""
    try:
        data, info = read_regular(path)
        now = os.stat(path)
    except (FileNotFoundError, Changed):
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
            # Read only, so held to plain JSON, not to the settings file's rewrite rules; NaN and
            # Infinity are not JSON at all.
            text, _ = read_regular(path)
            servers = json.loads(text.decode("utf-8"),
                                 parse_constant=no_json_constant).get("mcpServers")
            if not isinstance(servers, dict):
                raise ValueError("no mcpServers object")
        except (OSError, ValueError, AttributeError, RecursionError, Changed):
            warnings.append(f"warning: skipped a malformed manifest for {plugin}")
            continue
        names.extend(sorted(servers))
    return files, names, warnings


def staging_folder(directory):
    """The private staging folder beside the settings file. Every file in it is this script's."""
    return os.path.join(directory, ".deny-plugin-connectors.staging")


def open_staging(directory):
    """The staging folder, created if need be and emptied of what a stopped run left.

    The caller holds the lock, so no live run is using a file in it.
    """
    staging = staging_folder(directory)
    if os.path.lexists(staging) and (os.path.islink(staging) or not os.path.isdir(staging)):
        raise Refused(1, "refused: the staging folder beside the settings file is not a folder; "
                         "fix it and rerun")
    os.makedirs(staging, mode=0o700, exist_ok=True)
    for name in os.listdir(staging):
        discard(os.path.join(staging, name))
    return staging


def publish(link, settings_path, staging, snapshot, data, info):
    """Replace the settings file with data if it still holds snapshot. Returns False if it changed."""
    fd, tmp = tempfile.mkstemp(dir=staging)
    try:
        # The staged file stays 0600 until it has the group of the file it replaces; only then does
        # it take that file's permission bits, never setuid, setgid or sticky bits. If the group
        # cannot be kept, the group bits are cleared, so it never admits a group the old one did not.
        mode = stat.S_IMODE(info.st_mode) & 0o777
        with contextlib.suppress(PermissionError):
            os.fchown(fd, -1, info.st_gid)
        if os.fstat(fd).st_gid != info.st_gid:
            mode &= ~0o070
        os.fchmod(fd, mode)
        with os.fdopen(fd, "wb") as f:
            f.write(data)
        checkpoint("before-compare")
        checkpoint("during-compare-read")
        # The settings link must still lead to the same file, and it must still hold what was read.
        if os.path.realpath(link) != settings_path or current_bytes(settings_path) != snapshot:
            return False
        os.replace(tmp, settings_path)
        return True
    finally:
        discard(tmp)


def take_lock(directory):
    """Open and take the lock beside the settings file, refusing anything not a regular file."""
    lock_path = os.path.join(directory, "deny-plugin-connectors.lock")
    if os.path.lexists(lock_path) and not os.path.isfile(lock_path):
        raise Refused(1, "refused: the lock beside the settings file is not a regular file; "
                         "fix it and rerun")
    fd = os.open(lock_path, os.O_WRONLY | os.O_APPEND | os.O_CREAT | os.O_NONBLOCK, 0o600)
    lock = os.fdopen(fd, "a")
    fcntl.flock(lock, fcntl.LOCK_EX)
    return lock


def run(link, synced, plugins):
    for position, plugin in enumerate(plugins, start=1):
        if not PLUGIN_NAME.fullmatch(plugin):
            # The argument is not echoed: it may be a path.
            raise Refused(64, "usage: deny-plugin-connectors.sh <plugin>... (argument "
                              f"{position} is not a plain plugin name)")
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

    # A read-only look first: with nothing to add and nothing left by a stopped run, the run needs
    # no lock and writes nothing. A linked settings file is resolved, so it is written through.
    settings_path = os.path.realpath(link)
    directory = os.path.dirname(settings_path) or "."
    try:
        _, data, _ = read_settings(settings_path)
        new, denied = missing(entries, data), data["deniedMcpServers"]
    except Changed:
        new, denied = entries, []
    staging = staging_folder(directory)
    left_behind = os.path.isdir(staging) and bool(os.listdir(staging))
    if new or left_behind:
        with take_lock(directory):
            for _ in range(ATTEMPTS):
                # Resolved on every attempt, so a profile switched mid-run is the one written.
                settings_path = os.path.realpath(link)
                staging = open_staging(os.path.dirname(settings_path) or ".")
                try:
                    snapshot, data, info = read_settings(settings_path)
                except Changed:
                    continue
                new, denied = missing(entries, data), data["deniedMcpServers"]
                if not new:
                    break
                denied.extend(new)
                text = json.dumps(data, indent=2, allow_nan=False) + "\n"
                if publish(link, settings_path, staging, snapshot, text.encode("utf-8"), info):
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
