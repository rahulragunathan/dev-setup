"""Turn this machine's list of private folders into Claude Code deny rules.

Run by blocked-folders.sh as `python3 -I blocked_folders.py LIST SETTINGS`; see that script for
the list's format and the exit codes.

Output never holds a listed folder's path, or the settings or record path: a folder is named by
its line in the list, and the files by what they are (KI-10).
"""
import collections
import contextlib
import fcntl
import hashlib
import json
import math
import os
import re
import stat
import sys
import tempfile

# Characters a permission pattern reads as syntax. A folder whose path holds one would get a rule
# that matches other paths too, so it is not blocked and the user is told which line it is on.
PATTERN_CHARS = set("*?[]{}\\")
# The rules rules_for() writes, with the folder's path in the group.
RULE_SHAPE = re.compile(r"(?:Read|Edit)\(/(/.*)/\*\*\)")
# A file that keeps changing is left alone after this many tries.
ATTEMPTS = 3
# Temp files are named so a sweep can tell them from anything else in the folder.
TEMP_PREFIX = ".blocked-folders.tmp-"
TEMP_SUFFIX = ".partial"
TEMP_NAME = re.compile(re.escape(TEMP_PREFIX) + r"[A-Za-z0-9_]+" + re.escape(TEMP_SUFFIX))


class Refused(Exception):
    """Stop the run with an exit code and a message; the caller prints it."""

    def __init__(self, code, message):
        super().__init__(message)
        self.code = code


def checkpoint(stage):
    """A named point in a run. Does nothing; a test harness replaces it to act at that point."""


def rules_for(folder):
    # An absolute path takes a leading // in a rule; the path already supplies one slash.
    # Measured on Claude Code 2.1.322: this form blocks paths with spaces (REFERENCE.md).
    return [f"Read(/{folder}/**)", f"Edit(/{folder}/**)"]


def has_control(text):
    return any(ord(c) < 0x20 or ord(c) == 0x7F or c in "\x85\u2028\u2029" for c in text)


def folder_problem(path):
    """Why a path cannot have a rule, or None. read_folders() and is_managed() both use it."""
    if PATTERN_CHARS & set(path):
        return "its path holds a pattern character"
    if has_control(path):
        return "its path holds a control character"
    # .. is not collapsed: through a link it can name a different folder than it reads as.
    if ".." in path.split("/"):
        return "its path holds a .. segment"
    return None


def normalise(line):
    # normpath drops . segments and doubled or trailing slashes; a leading // stays one /.
    return "/" + os.path.normpath(line).lstrip("/")


def is_managed(rule):
    """True only for a rule rules_for() could have written for a folder read_folders() accepts."""
    match = RULE_SHAPE.fullmatch(rule) if isinstance(rule, str) else None
    if not match:
        return False
    path = match.group(1)
    return folder_problem(path) is None and path != "/" and normalise(path) == path


def read_regular(path, role, missing_ok=False):
    """The file's bytes, or None if it is absent and missing_ok. Refuses anything not a file.

    The check comes first so a FIFO or a device never blocks the run.
    """
    if not os.path.lexists(path):
        if missing_ok:
            return None
        raise Refused(1, f"error: {role} is missing; nothing changed")
    if not os.path.isfile(path):
        raise Refused(1, f"error: {role} is not a regular file; nothing changed")
    try:
        with open(path, "rb") as f:
            return f.read()
    except FileNotFoundError:
        if missing_ok:
            return None
        raise Refused(1, f"error: {role} is missing; nothing changed")
    except OSError:
        raise Refused(1, f"error: cannot read {role}; nothing changed")


def read_folders(list_path):
    """Return ([(list line, folder)], [warning]): each folder once, normalised, by file line."""
    try:
        text = read_regular(list_path, "the list").decode("utf-8")
    except UnicodeDecodeError:
        raise Refused(1, "error: the list is not UTF-8 text; nothing changed")
    folders, warnings, seen = [], [], set()
    # Only \n ends a line, as in an editor; splitlines() would also split on Unicode separators.
    for number, raw in enumerate(text.split("\n"), start=1):
        # Drops the \r of a CRLF line, and spaces and tabs at either end.
        line = raw.strip(" \t\r")
        if not line or line.startswith("#"):
            continue
        # A relative or ~ path would make a rule that matches nothing, so blocking would look done.
        if not line.startswith("/"):
            warnings.append(f"warning: skipped list line {number}, not an absolute path")
            continue
        problem = folder_problem(line)
        if problem:
            warnings.append(f"warning: list line {number} not blocked: {problem}")
            continue
        folder = normalise(line)
        if folder == "/":
            # A rule for the whole disk would block everything.
            warnings.append(f"warning: skipped list line {number}, the root folder")
            continue
        if folder not in seen:
            seen.add(folder)
            folders.append((number, folder))
    return folders, warnings


def strict_json(data, role):
    """Parse JSON that this script can write back unchanged, or refuse.

    deny_plugin_connectors.py holds a copy of this parser; a fix to one belongs in both.
    """

    def no_duplicates(pairs):
        keys = [k for k, _ in pairs]
        if len(keys) != len(set(keys)):
            raise ValueError("duplicate key")
        return dict(pairs)

    def finite(text):
        number = float(text)
        if not math.isfinite(number):
            raise ValueError("number out of range")
        return number

    def no_constant(name):
        raise ValueError(f"{name} is not JSON")

    try:
        return json.loads(data.decode("utf-8"), object_pairs_hook=no_duplicates,
                          parse_float=finite, parse_constant=no_constant)
    except (ValueError, RecursionError):
        raise Refused(1, f"error: {role} is not valid JSON this script can rewrite (a repeated "
                         "key, a number out of range, or too deep); nothing changed")


def read_settings(target):
    """Return (bytes or None if absent, parsed settings, mode or None)."""
    snapshot = read_regular(target, "the settings file", missing_ok=True)
    if snapshot is None:
        return None, {}, None
    settings = strict_json(snapshot, "the settings file")
    permissions = settings.get("permissions", {}) if isinstance(settings, dict) else None
    if not isinstance(permissions, dict) or not isinstance(permissions.get("deny", []), list):
        raise Refused(1, "error: the settings file has no usable permissions.deny list; "
                         "nothing changed")
    # Permission bits only: a replacement never inherits setuid, setgid or sticky bits.
    return snapshot, settings, stat.S_IMODE(os.stat(target).st_mode) & 0o777


def read_managed(state_path):
    """The rules the last run wrote, or None when there is no record at all.

    A line this script could never have written is never treated as its own, so a substituted
    record cannot make it remove a rule the user wrote.
    """
    data = read_regular(state_path, "the ownership record", missing_ok=True)
    if data is None:
        return None
    try:
        lines = {line for line in data.decode("utf-8").split("\n") if line.strip()}
    except UnicodeDecodeError:
        raise Refused(1, "error: the ownership record is not UTF-8 text; nothing changed")
    rules = {r for r in lines if is_managed(r)}
    if len(rules) < len(lines):
        print(f"warning: the ownership record holds {len(lines) - len(rules)} lines this script "
              "never writes; they are not treated as its own")
    return rules


def reconcile(deny, claims, wanted):
    """Drop what the last run wrote, then add the wanted rules. Returns (new deny, managed now).

    Each claim removes one copy of its rule, so a copy the user wrote beside it stays. A wanted
    rule the user already wrote by hand stays theirs: it is not recorded as managed, so a later
    run never removes it. An entry that is not a string is the user's.
    """
    remaining = collections.Counter(claims)
    users_own = []
    for r in deny:
        if isinstance(r, str) and remaining[r]:
            remaining[r] -= 1
        else:
            users_own.append(r)
    managed_now = [r for r in wanted if r not in users_own]
    return users_own + managed_now, managed_now


def stage(directory, data, mode):
    """Write data to a temp file in directory. Returns (temp path, (device, inode))."""
    fd, tmp = tempfile.mkstemp(dir=directory, prefix=TEMP_PREFIX, suffix=TEMP_SUFFIX)
    try:
        # mkstemp makes the file 0600; a replacement keeps the mode of the file it replaces.
        if mode is not None:
            os.fchmod(fd, mode)
        with os.fdopen(fd, "wb") as f:
            f.write(data)
            identity = os.fstat(f.fileno())
    except BaseException:
        discard(tmp)
        raise
    return tmp, (identity.st_dev, identity.st_ino)


def write_atomically(path, text):
    # Write beside the target and rename, so a crash never leaves a half-written file.
    directory = os.path.dirname(path) or "."
    try:
        mode = stat.S_IMODE(os.stat(path).st_mode) & 0o777
    except FileNotFoundError:
        mode = None
    tmp, _ = stage(directory, text.encode("utf-8"), mode)
    try:
        os.replace(tmp, path)
    except BaseException:
        discard(tmp)
        raise


def discard(tmp):
    with contextlib.suppress(FileNotFoundError):
        os.unlink(tmp)


def sha256(data):
    return None if data is None else hashlib.sha256(data).hexdigest()


def current_state(target):
    """(SHA-256 or None, (device, inode) or None) of the settings file now."""
    try:
        with open(target, "rb") as f:
            info = os.fstat(f.fileno())
            return sha256(f.read()), (info.st_dev, info.st_ino)
    except FileNotFoundError:
        return None, None


def recover(pending_path, state_path, target):
    """Settle the record of a run that stopped part-way through publishing.

    The pending file holds the SHA-256 of the settings before and after that run's write, the
    file it staged, the rules it claimed before (`old`) and the rules it meant to claim (`rules`).
    If the settings are the very file it wrote, its claims stand. If they are still the bytes it
    read, its old claims stand. Otherwise someone changed the file since, so only a rule claimed
    both before and after stays claimed; every other rule is treated as the user's. A pending file
    that cannot be read gives up every claim. Either way the result over-blocks; it never removes
    a rule the user wrote.
    """
    data = read_regular(pending_path, "the pending claim", missing_ok=True)
    if data is None:
        return
    try:
        pending = json.loads(data.decode("utf-8"))
        old, new = pending["old"], pending["rules"]
        if not all(isinstance(r, str) and is_managed(r) for r in old + new):
            raise ValueError("not a managed rule")
        written = [pending["device"], pending["inode"]]
    except (ValueError, KeyError, TypeError, RecursionError):
        claims = []
    else:
        digest, identity = current_state(target)
        if digest == pending["after"] and identity is not None and list(identity) == written:
            claims = new
        elif digest == pending["before"]:
            claims = old
        else:
            claims = [r for r in old if r in new]
    write_atomically(state_path, "".join(r + "\n" for r in claims))
    os.unlink(pending_path)
    print("warning: an earlier run was interrupted; the record now claims only rules this script "
          "can show it wrote, and any other rule is kept as yours")


def sweep_stale_temps(directories):
    """Delete temp files a stopped run left; they can hold a copy of the settings.

    Only this script makes files with that name, and the caller holds the lock, so no live run is
    using one.
    """
    for directory in directories:
        if os.path.isdir(directory):
            for name in os.listdir(directory):
                if TEMP_NAME.fullmatch(name):
                    discard(os.path.join(directory, name))


def publish(target, snapshot, data, mode, pending_path, state_path, claims, managed_now):
    """Replace the settings file with data if it still holds snapshot. Returns False if it changed.

    The claim is written first, tied to the exact file staged for the rename, so recover() can tell
    a write that landed from one that never happened. The compare comes last before the rename.
    """
    tmp, identity = stage(os.path.dirname(target) or ".", data, mode)
    try:
        write_atomically(pending_path, json.dumps({
            "before": sha256(snapshot), "after": sha256(data),
            "device": identity[0], "inode": identity[1],
            "old": sorted(claims), "rules": managed_now}))
        checkpoint("after-pending")
        checkpoint("before-compare")
        if current_state(target)[0] != sha256(snapshot):
            os.unlink(pending_path)
            discard(tmp)
            return False
        os.replace(tmp, target)
    except BaseException:
        discard(tmp)
        raise
    checkpoint("after-settings")
    try:
        write_atomically(state_path, "".join(r + "\n" for r in managed_now))
        os.unlink(pending_path)
    except OSError:
        # The pending file stays, so the next run can settle the record.
        raise Refused(1, "error: the settings file was updated, but the ownership record could "
                         "not be written; rerun to settle it")
    return True


def report(folders, deny, new_deny):
    """The added and removed lines: counts and list lines, never a rule, which holds a path."""
    lines = []
    left = collections.Counter(r for r in new_deny if isinstance(r, str))
    removed = 0
    for r in deny:
        if isinstance(r, str) and left[r]:
            left[r] -= 1
        elif isinstance(r, str):
            removed += 1
    if removed:
        lines.append(f"removed: {removed} rules no longer listed")
    added = [r for r in new_deny if r not in deny]
    for number, folder in folders:
        count = sum(1 for r in rules_for(folder) if r in added)
        if count:
            lines.append(f"added: {count} rules (list line {number})")
    return lines


def sidecar_paths(settings_path):
    """The record, pending claim and lock for a settings file, beside the path it was given.

    Each settings file has its own, so a run against another file never shares the default's.
    """
    config_dir = os.path.dirname(settings_path) or "."
    name = os.path.basename(settings_path)
    stem = "blocked-folders" if name == "settings.json" else f"blocked-folders.{name}"
    return [os.path.join(config_dir, stem + suffix) for suffix in (".rules", ".pending", ".lock")]


def distinct(paths):
    """True when no two paths name the same file, by identity or by a case-blind spelling."""
    seen_names, seen_files = set(), set()
    for path in paths:
        name = os.path.realpath(path).casefold()
        if name in seen_names:
            return False
        seen_names.add(name)
        with contextlib.suppress(FileNotFoundError):
            info = os.stat(path)
            if (info.st_dev, info.st_ino) in seen_files:
                return False
            seen_files.add((info.st_dev, info.st_ino))
    return True


def run(list_path, settings_path):
    # JSON has no comments, so the rules this script owns are recorded beside the settings file
    # it was given, with the pending claim and the lock, all named after that file.
    state_path, pending_path, lock_path = sidecar_paths(settings_path)
    config_dir = os.path.dirname(settings_path) or "."
    # The settings file itself is resolved, so a link to it is written through, not replaced.
    target = os.path.realpath(settings_path)
    if not distinct([list_path, target, state_path, pending_path, lock_path]):
        raise Refused(1, "error: the list, the settings file and the files kept beside it must be "
                         "different files; nothing changed")
    # A missing list changes nothing, so deleting it by accident never quietly unblocks a folder.
    if not os.path.isfile(list_path):
        raise Refused(2, f"not set up: no list at {list_path}; no folders are blocked")

    os.makedirs(config_dir, exist_ok=True)
    # Two runs at once could each read the record before the other writes it. Only this script
    # takes the lock; other writers to the settings file are caught by the compare in publish().
    with open(lock_path, "a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        # The list is read under the lock, so a run never applies a list that changed while it
        # waited.
        folders, warnings = read_folders(list_path)
        wanted = [r for _, folder in folders for r in rules_for(folder)]
        sweep_stale_temps({config_dir, os.path.dirname(target)})
        recover(pending_path, state_path, target)
        managed_before = read_managed(state_path)
        claims = None
        for _ in range(ATTEMPTS):
            snapshot, settings, mode = read_settings(target)
            deny = list(settings.get("permissions", {}).get("deny", []))
            if claims is None:
                # Read once, against the first read: a claim to a rule already gone is dropped,
                # and a wanted rule the user adds mid-run stays the user's.
                claims = [r for r in sorted(managed_before or ()) if r in deny]
            new_deny, managed_now = reconcile(deny, claims, wanted)
            if new_deny == deny:
                # Nothing to change in the settings, so nothing is written over them, whatever
                # their formatting, and a busy file never blocks the run.
                if managed_before is None or set(managed_now) != managed_before:
                    write_atomically(state_path, "".join(r + "\n" for r in managed_now))
                break
            settings.setdefault("permissions", {})["deny"] = new_deny
            data = (json.dumps(settings, indent=2, allow_nan=False) + "\n").encode("utf-8")
            if publish(target, snapshot, data, mode, pending_path, state_path, claims,
                       managed_now):
                break
        else:
            raise Refused(3, "error: the settings file changed while running; nothing changed, "
                             "rerun")

    # Reported only now, so a refused run never says what it did not do.
    for line in warnings:
        print(line)
    if not folders:
        print("warning: the list is empty; no folders are blocked")
    for number, folder in folders:
        if not os.path.isdir(folder):
            # Still blocked: Drive may simply not have synced it to this machine yet.
            print(f"missing folder: list line {number}")
    if managed_before is None and any(r in deny for r in wanted):
        # Without the record, a rule this script wrote looks like one the user wrote, and is never
        # removed. That fails safe, but it breaks the "replaces only its own rules" promise, so say so.
        print("warning: no record of the rules this script wrote; matching rules already in "
              "the settings file are treated as yours and will not be removed")
    for line in report(folders, deny, new_deny):
        print(line)
    if folders:
        print(f"ok: {len(folders)} folders blocked")
    return 0


def main(argv):
    try:
        return run(argv[0], argv[1])
    except Refused as refusal:
        print(refusal)
        return refusal.code
    except OSError as e:
        # The message names the failure, never the path, which can sit under a private folder.
        print(f"error: a file operation failed ({e.strerror}); check the list and the files beside "
              "the settings file")
        return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
