"""Turn this machine's list of private folders into Claude Code deny rules.

Run by blocked-folders.sh as `python3 -I blocked_folders.py LIST SETTINGS`; see that script for
the list's format and the exit codes.

Output never holds a listed folder's path, or the settings or record path: a folder is named by
its line in the list, and the files by what they are (KI-10).
"""
import contextlib
import fcntl
import glob
import hashlib
import json
import os
import re
import stat
import sys
import tempfile

# Characters a permission pattern reads as syntax. A folder whose path holds one would get a rule
# that matches other paths too, so it is not blocked and the user is told which line it is on.
PATTERN_CHARS = set("*?[]{}\\")
# The only lines the record may hold: the rules rules_for() writes.
MANAGED_RULE = re.compile(r"(Read|Edit)\(//.+/\*\*\)")
# A file that keeps changing is left alone after this many tries.
ATTEMPTS = 3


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


def read_folders(list_path):
    """Return ([(list line, folder)], [warning]): each folder once, normalised, by file line."""
    try:
        with open(list_path, encoding="utf-8") as f:
            lines = f.read().splitlines()
    except UnicodeDecodeError:
        raise Refused(1, "error: the list is not UTF-8 text; nothing changed")
    folders, warnings, seen = [], [], set()
    for number, raw in enumerate(lines, start=1):
        # strip() also drops the \r of a CRLF line and trailing spaces.
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        # A relative or ~ path would make a rule that matches nothing, so blocking would look done.
        if not line.startswith("/"):
            warnings.append(f"warning: skipped list line {number}, not an absolute path")
            continue
        if PATTERN_CHARS & set(line):
            warnings.append(f"warning: list line {number} not blocked: its path holds a pattern "
                            "character")
            continue
        # normpath drops ., .. and doubled or trailing slashes; a leading // stays one /.
        folder = "/" + os.path.normpath(line).lstrip("/")
        if folder == "/":
            # A rule for the whole disk would block everything, and no record line can hold it.
            warnings.append(f"warning: skipped list line {number}, the root folder")
            continue
        if folder not in seen:
            seen.add(folder)
            folders.append((number, folder))
    return folders, warnings


def read_settings(settings_path):
    """Return (bytes or None if absent, parsed settings). Refuses anything it must not write over."""
    # A broken settings file disables every setting in it, so never write over one.
    if os.path.lexists(settings_path) and not os.path.isfile(settings_path):
        raise Refused(1, "error: the settings file is not a regular file; nothing changed")
    try:
        with open(settings_path, "rb") as f:
            snapshot = f.read()
    except FileNotFoundError:
        return None, {"permissions": {"deny": []}}
    except OSError:
        raise Refused(1, "error: cannot read the settings file; nothing changed")
    try:
        settings = json.loads(snapshot.decode("utf-8"))
    except ValueError:
        raise Refused(1, "error: the settings file is not valid JSON; nothing changed")
    unusable = Refused(1, "error: the settings file has no usable permissions.deny list; "
                          "nothing changed")
    if not isinstance(settings, dict):
        raise unusable
    permissions = settings.setdefault("permissions", {})
    if not isinstance(permissions, dict) or not isinstance(permissions.setdefault("deny", []), list):
        raise unusable
    return snapshot, settings


def read_managed(state_path):
    """The rules the last run wrote, or None when there is no record at all."""
    try:
        with open(state_path, encoding="utf-8") as f:
            rules = {line.rstrip("\n") for line in f if line.strip()}
    except FileNotFoundError:
        return None
    except UnicodeDecodeError:
        raise Refused(1, "error: the ownership record is not UTF-8 text; nothing changed")
    except OSError:
        raise Refused(1, "error: cannot read the ownership record; nothing changed")
    # A rule this script never writes must never be removed as one of its own.
    if any(not MANAGED_RULE.fullmatch(r) for r in rules):
        raise Refused(1, "error: the ownership record holds a line this script never writes; "
                         "nothing changed")
    return rules


def reconcile(deny, managed_before, wanted):
    """Drop what the last run wrote, then add the wanted rules. Returns (new deny, managed now).

    A wanted rule the user already wrote by hand stays theirs: it is not recorded as managed, so a
    later run never removes it. An entry that is not a string is the user's.
    """
    users_own = [r for r in deny if not (isinstance(r, str) and r in managed_before)]
    managed_now = [r for r in wanted if r not in users_own]
    return users_own + managed_now, managed_now


def write_atomically(path, text):
    # Write beside the target and rename, so a crash never leaves a half-written file.
    directory = os.path.dirname(path) or "."
    os.makedirs(directory, exist_ok=True)
    tmp = stage(path, text.encode("utf-8"))
    try:
        os.replace(tmp, path)
    except BaseException:
        discard(tmp)
        raise


def stage(path, data):
    """Write data to a temp file beside path, ready to rename over it. Returns the temp path."""
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path) or ".", prefix=".blocked-folders.")
    try:
        # mkstemp makes the file 0600; the replacement keeps the mode of the file it replaces.
        with contextlib.suppress(FileNotFoundError):
            os.fchmod(fd, stat.S_IMODE(os.stat(path).st_mode))
        with os.fdopen(fd, "wb") as f:
            f.write(data)
    except BaseException:
        discard(tmp)
        raise
    return tmp


def discard(tmp):
    with contextlib.suppress(FileNotFoundError):
        os.unlink(tmp)


def current_bytes(path):
    """The file's bytes now, or None if it is absent: what the snapshot is compared with."""
    try:
        with open(path, "rb") as f:
            return f.read()
    except FileNotFoundError:
        return None


def recover(pending_path, state_path, target):
    """Finish or drop the record of a run that stopped between its settings and record writes.

    The pending file holds the rules that run meant to record and the SHA-256 of the settings
    bytes it wrote. If the settings file still holds exactly those bytes, its write landed, so its
    rules are recorded. Otherwise it is dropped: the record then describes the older settings, and
    any rule the stopped run added looks like the user's and stays. That over-blocks; it never
    removes a rule the user wrote.
    """
    try:
        with open(pending_path, encoding="utf-8") as f:
            pending = json.load(f)
        rules = pending["rules"]
        landed = (isinstance(rules, list)
                  and all(isinstance(r, str) and MANAGED_RULE.fullmatch(r) for r in rules)
                  and pending["sha256"] == hashlib.sha256(current_bytes(target) or b"").hexdigest())
    except FileNotFoundError:
        return
    except (ValueError, KeyError, TypeError):
        landed = False
    if landed:
        write_atomically(state_path, "".join(r + "\n" for r in rules))
        print("warning: an earlier run was interrupted after it wrote the settings file; its "
              "rules are now recorded")
    else:
        print("warning: an earlier run was interrupted; any rule it added is kept as yours")
    os.unlink(pending_path)


def sweep_stale_temps(directories):
    """Delete temp files a stopped run left; they can hold a copy of the settings.

    Only this script makes them, and the caller holds the lock, so no live run is using one.
    """
    for directory in directories:
        for path in glob.glob(os.path.join(glob.escape(directory), ".blocked-folders.*")):
            discard(path)


def publish(target, snapshot, data, pending_path, state_path, managed_now, record):
    """Replace the settings file with data if it still holds snapshot. Returns False if it changed.

    The claim goes first, tied to the exact bytes it is for, so recover() can tell a settings write
    that landed from one that never happened.
    """
    tmp = stage(target, data)
    try:
        checkpoint("before-compare")
        if current_bytes(target) != snapshot:
            return False
        write_atomically(pending_path, json.dumps(
            {"sha256": hashlib.sha256(data).hexdigest(), "rules": managed_now}))
        checkpoint("after-pending")
        os.replace(tmp, target)
        checkpoint("after-settings")
        write_atomically(state_path, record)
        os.unlink(pending_path)
        return True
    finally:
        discard(tmp)


def report(folders, deny, new_deny):
    """The added and removed lines: counts and list lines, never a rule, which holds a path."""
    lines = []
    removed = sum(1 for r in deny if r not in new_deny)
    if removed:
        lines.append(f"removed: {removed} rules no longer listed")
    added = [r for r in new_deny if r not in deny]
    for number, folder in folders:
        count = sum(1 for r in rules_for(folder) if r in added)
        if count:
            lines.append(f"added: {count} rules (list line {number})")
    return lines


def run(list_path, settings_path):
    # JSON has no comments, so the rules this script owns are recorded beside the settings file
    # it was given, with the pending claim and the lock.
    config_dir = os.path.dirname(settings_path) or "."
    state_path = os.path.join(config_dir, "blocked-folders.rules")
    pending_path = os.path.join(config_dir, "blocked-folders.pending")
    # The settings file itself is resolved, so a link to it is written through, not replaced.
    target = os.path.realpath(settings_path)
    if len({os.path.realpath(list_path), target, os.path.realpath(state_path)}) < 3:
        raise Refused(1, "error: the list, the settings file and the ownership record must be "
                         "three different files; nothing changed")

    # A missing list changes nothing, so deleting it by accident never quietly unblocks a folder.
    if not os.path.isfile(list_path):
        raise Refused(2, f"not set up: no list at {list_path}; no folders are blocked")
    folders, warnings = read_folders(list_path)
    for line in warnings:
        print(line)
    if not folders:
        print("warning: the list is empty; no folders are blocked")
    for number, folder in folders:
        if not os.path.isdir(folder):
            # Still blocked: Drive may simply not have synced it to this machine yet.
            print(f"missing folder: list line {number}")
    wanted = [r for _, folder in folders for r in rules_for(folder)]

    os.makedirs(config_dir, exist_ok=True)
    # Two runs at once could each read the record before the other writes it. Only this script
    # takes the lock; other writers to the settings file are caught by the compare below.
    with open(os.path.join(config_dir, "blocked-folders.lock"), "a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        sweep_stale_temps({config_dir, os.path.dirname(target)})
        recover(pending_path, state_path, target)
        # Read once, before any attempt: every attempt reconciles against what the last
        # completed run wrote, so a wanted rule the user adds mid-run stays the user's.
        managed_before = read_managed(state_path)
        known = managed_before if managed_before is not None else set()
        for _ in range(ATTEMPTS):
            snapshot, settings = read_settings(target)
            deny = list(settings["permissions"]["deny"])
            new_deny, managed_now = reconcile(deny, known, wanted)
            settings["permissions"]["deny"] = new_deny
            data = (json.dumps(settings, indent=2) + "\n").encode("utf-8")
            record = "".join(r + "\n" for r in managed_now)
            if data == snapshot:
                # The settings file already says this, so nothing is written over it, and a
                # busy file never blocks a run with nothing to change.
                if managed_before is None or set(managed_now) != managed_before:
                    write_atomically(state_path, record)
                break
            if publish(target, snapshot, data, pending_path, state_path, managed_now, record):
                break
        else:
            raise Refused(3, "error: the settings file changed while running; nothing changed, "
                             "rerun")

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
        print(f"error: a file operation failed ({e.strerror}); check the files beside the "
              "settings file")
        return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
