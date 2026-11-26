"""Turn this machine's list of private folders into Claude Code deny rules.

Run by blocked-folders.sh as `python3 -I blocked_folders.py LIST SETTINGS`; see that script for
the list's format and the exit codes.

Output never holds a listed folder's path, or the list, settings or record path: a folder is named
by its line in the list, and the files by what they are (KI-10).

The script only adds rules; it never removes one. Removal would need proof that a rule is still
the script's own, and while Claude Code and editors also write settings.json no such proof holds.
A rule left by a folder no longer listed only over-blocks, which is the safe direction, and the
script reports how many there are so the user can remove them by hand. The record it keeps beside
the settings file serves that report and nothing else, so a wrong record can only miscount.
"""
import contextlib
import decimal
import fcntl
import json
import math
import os
import re
import stat
import sys
import tempfile
import unicodedata

# Characters a permission pattern reads as syntax. A folder whose path holds one would get a rule
# that matches other paths too, so it is not blocked and the user is told which line it is on.
PATTERN_CHARS = set("*?[]{}\\")
# The rules rules_for() writes, with the folder's path in the group.
RULE_SHAPE = re.compile(r"(?:Read|Edit)\(/(/.*)/\*\*\)")
# A file that keeps changing is left alone after this many tries.
ATTEMPTS = 3


class Refused(Exception):
    """Stop the run with an exit code and a message; the caller prints it."""

    def __init__(self, code, message):
        super().__init__(message)
        self.code = code


class Changed(Exception):
    """The file changed while it was read; the attempt starts again."""


def checkpoint(stage):
    """A named point in a run. Does nothing; a test harness replaces it to act at that point."""


def rules_for(folder):
    # An absolute path takes a leading // in a rule; the path already supplies one slash.
    # Measured on Claude Code 2.1.322: this form blocks paths with spaces (REFERENCE.md).
    return [f"Read(/{folder}/**)", f"Edit(/{folder}/**)"]


def has_control(text):
    # Cc is every C0 and C1 control and DEL; Zl and Zp are the Unicode line and paragraph breaks.
    return any(unicodedata.category(c) in ("Cc", "Zl", "Zp") for c in text)


def folder_problem(path):
    """Why a path cannot have a rule, or None."""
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


def read_regular(path, role, missing_ok=False):
    """Return (bytes, stat of the open file), or (None, None) if absent and missing_ok.

    The type is checked first, so a FIFO or a device never blocks the run, and checked again on
    the open descriptor. Changed is raised if the file changed while it was read.
    """
    if not os.path.lexists(path):
        if missing_ok:
            return None, None
        raise Refused(1, f"error: {role} is missing; nothing changed")
    if not os.path.isfile(path):
        raise Refused(1, f"error: {role} is not a regular file; nothing changed")
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK)
    except FileNotFoundError:
        if missing_ok:
            return None, None
        raise Refused(1, f"error: {role} is missing; nothing changed")
    except OSError:
        raise Refused(1, f"error: cannot read {role}; nothing changed")
    with os.fdopen(fd, "rb") as f:
        before = os.fstat(f.fileno())
        if not stat.S_ISREG(before.st_mode):
            raise Refused(1, f"error: {role} is not a regular file; nothing changed")
        checkpoint("during-read")
        data = f.read()
        after = os.fstat(f.fileno())
    if (before.st_mtime_ns, before.st_ctime_ns, before.st_size) != \
            (after.st_mtime_ns, after.st_ctime_ns, after.st_size):
        raise Changed()
    return data, after


def read_folders(list_path):
    """Return ([(list line, folder)], [warning]): each folder once, normalised, by file line."""
    data, _ = read_regular(list_path, "the list")
    try:
        text = data.decode("utf-8")
    except UnicodeDecodeError:
        raise Refused(1, "error: the list is not UTF-8 text; nothing changed")
    folders, warnings, seen = [], [], set()
    # Only \n ends a line, as in an editor; splitlines() would also split on Unicode separators.
    for number, raw in enumerate(text.split("\n"), start=1):
        # One \r ending a CRLF line, and spaces at either end, are not part of the path. Any other
        # \r, or a tab, is a control character, so the line is refused rather than quietly changed.
        line = (raw[:-1] if raw.endswith("\r") else raw).strip(" ")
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

    A number must come back as the same value: no overflow, underflow or rounding.
    deny_plugin_connectors.py holds a copy of this parser; a fix to one belongs in both.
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

    def no_constant(name):
        raise ValueError(f"{name} is not JSON")

    try:
        return json.loads(data.decode("utf-8"), object_pairs_hook=no_duplicates,
                          parse_float=exact, parse_constant=no_constant)
    except (ValueError, RecursionError):
        raise Refused(1, f"error: {role} is not valid JSON this script can rewrite (a repeated "
                         "key, a number that would change, or too deep); nothing changed")


def read_settings(target):
    """Return (bytes or None if absent, parsed settings, stat of the file read or None)."""
    snapshot, info = read_regular(target, "the settings file", missing_ok=True)
    if snapshot is None:
        return None, {}, None
    settings = strict_json(snapshot, "the settings file")
    permissions = settings.get("permissions", {}) if isinstance(settings, dict) else None
    if not isinstance(permissions, dict) or not isinstance(permissions.get("deny", []), list):
        raise Refused(1, "error: the settings file has no usable permissions.deny list; "
                         "nothing changed")
    return snapshot, settings, info


def read_record(state_path):
    """The rules earlier runs added, as far as the record says. Used only to report leftovers."""
    data, _ = read_regular(state_path, "the record", missing_ok=True)
    if data is None:
        return set()
    try:
        return {line for line in data.decode("utf-8").split("\n") if RULE_SHAPE.fullmatch(line)}
    except UnicodeDecodeError:
        raise Refused(1, "error: the record is not UTF-8 text; nothing changed")


def stage(staging, data, info):
    """Write data to a temp file in the staging folder. Returns its path.

    The file stays 0600 until it has the group of the file it replaces (info); only then does it
    take that file's permission bits, never setuid, setgid or sticky bits. If the group cannot be
    kept, the group bits are cleared, so the file never admits a group the old one did not.
    """
    fd, tmp = tempfile.mkstemp(dir=staging)
    try:
        if info is not None:
            mode = stat.S_IMODE(info.st_mode) & 0o777
            with contextlib.suppress(PermissionError):
                os.fchown(fd, -1, info.st_gid)
            if os.fstat(fd).st_gid != info.st_gid:
                mode &= ~0o070
            os.fchmod(fd, mode)
        with os.fdopen(fd, "wb") as f:
            f.write(data)
    except BaseException:
        discard(tmp)
        raise
    return tmp


def write_atomically(staging, path, text, role):
    """Replace path with text through a staged file, so a crash never leaves it half-written."""
    if os.path.lexists(path) and not os.path.isfile(path):
        raise Refused(1, f"error: {role} is not a regular file; nothing changed")
    try:
        info = os.stat(path)
    except FileNotFoundError:
        info = None
    tmp = stage(staging, text.encode("utf-8"), info)
    try:
        os.replace(tmp, path)
    except BaseException:
        discard(tmp)
        raise


def discard(tmp):
    with contextlib.suppress(FileNotFoundError):
        os.unlink(tmp)


def current_bytes(target):
    """The bytes of the file at the settings path now; None if it is absent.

    Changed is raised if the file changed while it was read, or if it is no longer the file at the
    path once read, so a compare never passes on a file an editor replaced or edited mid-read.
    """
    data, info = read_regular(target, "the settings file", missing_ok=True)
    if data is None:
        return None
    try:
        now = os.stat(target)
    except FileNotFoundError:
        raise Changed()
    if (now.st_dev, now.st_ino) != (info.st_dev, info.st_ino):
        raise Changed()
    return data


def open_staging(directory):
    """The private staging folder beside the settings file, emptied of what a stopped run left.

    Every file in it is this script's own, so a stopped run's staged copy can be cleared without
    guessing from names. The caller holds the lock, so no live run is using one.
    """
    staging = os.path.join(directory, ".blocked-folders.staging")
    if os.path.lexists(staging) and (os.path.islink(staging) or not os.path.isdir(staging)):
        raise Refused(1, "error: the staging folder beside the settings file is not a folder; "
                         "nothing changed")
    os.makedirs(staging, mode=0o700, exist_ok=True)
    for name in os.listdir(staging):
        discard(os.path.join(staging, name))
    return staging


def publish(settings_path, target, staging, snapshot, data, info):
    """Replace the settings file with data if it still holds snapshot. Returns False if it changed.

    The compare comes last before the rename: the settings link must still lead to the same file,
    and that file must still hold what was read.
    """
    tmp = stage(staging, data, info)
    try:
        checkpoint("before-compare")
        checkpoint("during-compare-read")
        try:
            same = os.path.realpath(settings_path) == target and current_bytes(target) == snapshot
        except Changed:
            same = False
        if not same:
            discard(tmp)
            return False
        os.replace(tmp, target)
    except BaseException:
        discard(tmp)
        raise
    checkpoint("after-settings")
    return True


def sidecar_paths(settings_path):
    """The record for a settings file and the folder's lock.

    Each settings file has its own record; settings.json, in any case, keeps the name it has always
    had. Every run in the folder takes the one lock, since they share the staging folder.
    """
    config_dir = os.path.dirname(settings_path) or "."
    name = os.path.basename(settings_path)
    stem = "blocked-folders" if name.casefold() == "settings.json" else f"blocked-folders.{name}"
    return os.path.join(config_dir, stem + ".rules"), os.path.join(config_dir, "blocked-folders.lock")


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


def take_lock(lock_path):
    """Open and take the lock, refusing anything that is not a regular file."""
    if os.path.lexists(lock_path) and not os.path.isfile(lock_path):
        raise Refused(1, "error: the lock beside the settings file is not a regular file; "
                         "nothing changed")
    fd = os.open(lock_path, os.O_WRONLY | os.O_APPEND | os.O_CREAT | os.O_NONBLOCK, 0o600)
    lock = os.fdopen(fd, "a")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        checkpoint("lock-busy")
        fcntl.flock(lock, fcntl.LOCK_EX)
    return lock


def run(list_path, settings_path):
    state_path, lock_path = sidecar_paths(settings_path)
    config_dir = os.path.dirname(settings_path) or "."
    if not distinct([list_path, os.path.realpath(settings_path), state_path, lock_path]):
        raise Refused(1, "error: the list, the settings file and the files kept beside it must be "
                         "different files; nothing changed")
    # A missing list changes nothing, so deleting it by accident never quietly unblocks a folder.
    # Its path is not printed: it can sit under a private folder.
    if not os.path.lexists(list_path):
        raise Refused(2, "not set up: no list at the list path; no folders are blocked")

    os.makedirs(config_dir, exist_ok=True)
    checkpoint("before-lock")
    # Two runs at once could each write the record over the other's. Only this script takes the
    # lock; other writers to the settings file are caught by the compare in publish().
    with take_lock(lock_path):
        checkpoint("after-lock")
        # The list is read under the lock, so a run never applies a list that changed while it
        # waited.
        folders, warnings = read_folders(list_path)
        wanted = [r for _, folder in folders for r in rules_for(folder)]
        recorded = read_record(state_path)
        for _ in range(ATTEMPTS):
            # The link is resolved on every attempt, so a profile switched while the run waited
            # or retried is the one written.
            target = os.path.realpath(settings_path)
            try:
                snapshot, settings, info = read_settings(target)
            except Changed:
                continue
            deny = list(settings.get("permissions", {}).get("deny", []))
            added = [r for r in wanted if r not in deny]
            new_deny = deny + added
            if added:
                staging = open_staging(os.path.dirname(target) or ".")
                settings.setdefault("permissions", {})["deny"] = new_deny
                data = (json.dumps(settings, indent=2, allow_nan=False) + "\n").encode("utf-8")
                if not publish(settings_path, target, staging, snapshot, data, info):
                    continue
            break
        else:
            raise Refused(3, "error: the settings file changed while running; nothing changed, "
                             "rerun")
        # The record: every rule from the list, recorded before or wanted now, that is still in the
        # settings. A rule the user wrote that matches one is counted too, which can only overcount
        # leftovers; the record serves that count and nothing else.
        record = sorted({r for r in recorded | set(wanted) if r in new_deny})
        if set(record) != recorded:
            try:
                write_atomically(open_staging(config_dir), state_path,
                                 "".join(r + "\n" for r in record), "the record")
            except (OSError, Refused):
                if added:
                    raise Refused(1, "error: the settings file was updated, but the record could "
                                     "not be written; rerun so the leftover count is right")
                raise

    # Reported only now, so a refused run never says what it did not do.
    for line in warnings:
        print(line)
    if not folders:
        print("warning: the list is empty; no folders are blocked")
    for number, folder in folders:
        if not os.path.isdir(folder):
            # Still blocked: Drive may simply not have synced it to this machine yet.
            print(f"missing folder: list line {number}")
    for number, folder in folders:
        count = sum(1 for r in rules_for(folder) if r in added)
        if count:
            print(f"added: {count} rules (list line {number})")
    leftover = sum(1 for r in record if r not in wanted)
    if leftover:
        print(f"warning: {leftover} rules from folders no longer listed are still in the settings "
              "file; remove them by hand if you no longer want them")
    if folders:
        print(f"ok: {len(folders)} folders blocked")
    return 0


def main(argv):
    try:
        return run(argv[0], argv[1])
    except Refused as refusal:
        print(refusal)
        return refusal.code
    except Changed:
        print("error: a file changed while it was read; rerun")
        return 3
    except OSError as e:
        # The message names the failure, never the path, which can sit under a private folder.
        print(f"error: a file operation failed ({e.strerror}); check the list and the files beside "
              "the settings file")
        return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
