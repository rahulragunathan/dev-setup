"""Turn this machine's list of private folders into Claude Code deny rules.

Run by blocked-folders.sh as `python3 -I blocked_folders.py LIST SETTINGS`; see that script for
the list's format and the exit codes.

Output never holds a listed folder's path, or the list, settings or record path: a folder is named
by its line in the list, and the files by what they are (KI-10).

Ownership. The record holds the rules this script wrote, for one settings file it names. A claim
is given up whenever the script cannot show it still holds: when the record names another file,
when the rule is seen gone, and when an interrupted run left a claim that does not match the very
file it staged. A rule given up stays in the settings as the user's. That over-blocks; it never
removes a rule the user wrote.
"""
import collections
import contextlib
import decimal
import fcntl
import hashlib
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
# The record's first line names the settings file its claims are for.
RECORD_HEADER = "# settings: "
# What current_state() reports for a file renamed away while it was read: never a real digest.
SWAPPED = "swapped"
# A file that keeps changing is left alone after this many tries.
ATTEMPTS = 3
# Temp files are named so a sweep can tell them from anything else in the folder. mkstemp fills
# in exactly eight characters from this set.
TEMP_PREFIX = ".blocked-folders.tmp-"
TEMP_SUFFIX = ".partial"
TEMP_NAME = re.compile(re.escape(TEMP_PREFIX) + r"[a-z0-9_]{8}" + re.escape(TEMP_SUFFIX))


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
    # Cc is every C0 and C1 control and DEL; Zl and Zp are the Unicode line and paragraph breaks.
    return any(unicodedata.category(c) in ("Cc", "Zl", "Zp") for c in text)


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
    """Return (bytes, stat of the open file), or (None, None) if absent and missing_ok.

    The type is checked first, so a FIFO or a device never blocks the run, and checked again on
    the open descriptor.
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
        info = os.fstat(f.fileno())
        if not stat.S_ISREG(info.st_mode):
            raise Refused(1, f"error: {role} is not a regular file; nothing changed")
        return f.read(), info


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
        # The \r of a CRLF line, and spaces at either end, are not part of the path. A tab is: it
        # is a control character, so the line is refused rather than quietly changed.
        line = raw.rstrip("\r").strip(" ")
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

    A number must come back as the same value: no overflow, underflow or rounding. deny_plugin_
    connectors.py holds a copy of this parser; a fix to one belongs in both.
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


def read_managed(state_path, target, default_name):
    """Return (claims, warnings to report). Claims are None when there is no record file at all,
    and an empty set when the record claims nothing here.

    A line this script could never have written is never treated as its own, so a substituted
    record cannot make it remove a rule the user wrote. A record for another settings file claims
    nothing here. A record from before records named their file counts only for settings.json.
    """
    data, _ = read_regular(state_path, "the ownership record", missing_ok=True)
    if data is None:
        return None, []
    try:
        lines = [line for line in data.decode("utf-8").split("\n") if line.strip()]
    except UnicodeDecodeError:
        raise Refused(1, "error: the ownership record is not UTF-8 text; nothing changed")
    header = lines[0][len(RECORD_HEADER):] if lines and lines[0].startswith(RECORD_HEADER) else None
    body = lines[1:] if header is not None else lines
    for_another_file = header is not None and header != target
    legacy_for_another_file = header is None and not default_name
    if for_another_file or legacy_for_another_file:
        return set(), ["warning: the ownership record is for another settings file; its rules are "
                       "kept as yours"]
    rules, invalid = set(), 0
    for line in body:
        if is_managed(line):
            rules.add(line)
        else:
            invalid += 1
    warnings = []
    if invalid:
        warnings.append(f"warning: the ownership record holds {invalid} lines this script never "
                        "writes; they are not treated as its own")
    return rules, warnings


def record_text(target, rules):
    return "".join([RECORD_HEADER + target + "\n"] + [r + "\n" for r in rules])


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


def stage(directory, data, info):
    """Write data to a temp file in directory. Returns (temp path, (device, inode)).

    mkstemp makes the file 0600 with the folder's group; a replacement keeps the permission bits
    and the group of the file it replaces (info), never setuid, setgid or sticky bits.
    """
    fd, tmp = tempfile.mkstemp(dir=directory, prefix=TEMP_PREFIX, suffix=TEMP_SUFFIX)
    try:
        if info is not None:
            os.fchmod(fd, stat.S_IMODE(info.st_mode) & 0o777)
            # Allowed only for a group this user is in; otherwise the folder's group stays.
            with contextlib.suppress(PermissionError):
                os.fchown(fd, -1, info.st_gid)
        with os.fdopen(fd, "wb") as f:
            f.write(data)
            identity = os.fstat(f.fileno())
    except BaseException:
        discard(tmp)
        raise
    return tmp, (identity.st_dev, identity.st_ino)


def write_atomically(path, text, role):
    """Replace path with text through a temp file, so a crash never leaves it half-written."""
    _, info = read_regular(path, role, missing_ok=True)
    tmp, _ = stage(os.path.dirname(path) or ".", text.encode("utf-8"), info)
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
    """(SHA-256 or None, (device, inode) or None) of the file at the settings path now.

    The identity is taken from the open file and checked again against the path, so a file that
    an editor renamed away while it was read never counts as current.
    """
    data, info = read_regular(target, "the settings file", missing_ok=True)
    if data is None:
        return None, None
    with contextlib.suppress(FileNotFoundError):
        now = os.stat(target)
        if (now.st_dev, now.st_ino) == (info.st_dev, info.st_ino):
            return sha256(data), (info.st_dev, info.st_ino)
    return SWAPPED, None


def recover(pending_path, state_path, target):
    """Settle the record of a run that stopped part-way through publishing.

    The pending file names the file that run read and the file it staged, each with its SHA-256.
    If the settings are the very file it staged, its rename landed and its new claims stand. If
    they are still the very file it read, the rename never happened and the record, untouched,
    stands. Anything else (the old bytes in another file, a pending file that cannot be read)
    gives up every claim: the script cannot show who wrote what is there.
    """
    data, _ = read_regular(pending_path, "the pending claim", missing_ok=True)
    if data is None:
        return []
    try:
        pending = json.loads(data.decode("utf-8"))
        rules, after, before = pending["rules"], pending["after"], pending["before"]
        written = tuple(pending["staged"])
        # read is null when the settings file did not exist; then the rename either landed or it
        # did not, and only the staged file can show which.
        read = None if pending["read"] is None else tuple(pending["read"])
        valid = (isinstance(rules, list) and all(is_managed(r) for r in rules)
                 and isinstance(after, str) and (before is None or isinstance(before, str))
                 and len(written) == 2 and all(isinstance(n, int) for n in written)
                 and (read is None or len(read) == 2 and all(isinstance(n, int) for n in read)))
    except (ValueError, KeyError, TypeError, RecursionError):
        valid = False
    now = current_state(target)
    if valid and read is not None and now == (before, read):
        os.unlink(pending_path)
        return ["warning: an earlier run was interrupted before it wrote the settings file; "
                "nothing of it landed"]
    claims = rules if valid and now == (after, written) else []
    write_atomically(state_path, record_text(target, claims), "the ownership record")
    os.unlink(pending_path)
    return ["warning: an earlier run was interrupted; the record keeps only claims this script can "
            "show it made, and any other rule is kept as yours"]


def sweep_stale_temps(directories, live):
    """Delete temp files a stopped run left; they can hold a copy of the settings.

    Only this script makes files with that name, and the caller holds the lock, so no live run is
    using one. A live input that happens to match the name is never touched.
    """
    for directory in directories:
        if not os.path.isdir(directory):
            continue
        for name in os.listdir(directory):
            path = os.path.join(directory, name)
            if TEMP_NAME.fullmatch(name) and os.path.realpath(path) not in live:
                discard(path)


def publish(paths, snapshot, data, info, managed_now):
    """Replace the settings file with data if it still holds snapshot. Returns False if it changed.

    The claim is written first, tied to the exact file staged for the rename, so recover() can tell
    a write that landed from one that never happened. The compare comes last before the rename.
    """
    settings_path, target, state_path, pending_path = paths
    tmp, identity = stage(os.path.dirname(target) or ".", data, info)
    try:
        expected = sha256(snapshot)
        read = [info.st_dev, info.st_ino] if info is not None else None
        write_atomically(pending_path, json.dumps({
            "before": expected, "read": read, "after": sha256(data),
            "staged": list(identity), "rules": managed_now}), "the pending claim")
        checkpoint("after-pending")
        checkpoint("before-compare")
        # The settings link must still lead to the same file, and that file must still hold
        # what was read.
        if os.path.realpath(settings_path) != target or current_state(target)[0] != expected:
            os.unlink(pending_path)
            discard(tmp)
            return False
        os.replace(tmp, target)
    except BaseException:
        discard(tmp)
        raise
    checkpoint("after-settings")
    try:
        write_atomically(state_path, record_text(target, managed_now), "the ownership record")
    except (OSError, Refused):
        # The pending file stays, so the next run can settle the record.
        raise Refused(1, "error: the settings file was updated, but the ownership record could "
                         "not be written; rerun to settle it")
    try:
        os.unlink(pending_path)
    except OSError:
        raise Refused(1, "error: the settings file and the ownership record were updated, but the "
                         "pending claim could not be removed; rerun to clear it")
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
        lines.append(f"removed: {removed} rules this script had written")
    added = [r for r in new_deny if r not in deny]
    for number, folder in folders:
        count = sum(1 for r in rules_for(folder) if r in added)
        if count:
            lines.append(f"added: {count} rules (list line {number})")
    return lines


def sidecar_paths(settings_path):
    """The record and pending claim for a settings file, and the folder's lock.

    Each settings file has its own record and pending claim, so a run against another file never
    shares the default's. settings.json, in any case, keeps the names it has always had. Every run
    in the folder takes the one lock, since they share the folder's temp files.
    """
    config_dir = os.path.dirname(settings_path) or "."
    name = os.path.basename(settings_path)
    default = name.casefold() == "settings.json"
    stem = "blocked-folders" if default else f"blocked-folders.{name}"
    return (os.path.join(config_dir, stem + ".rules"), os.path.join(config_dir, stem + ".pending"),
            os.path.join(config_dir, "blocked-folders.lock"), default)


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


def open_lock(lock_path):
    """Open the lock file for flock, refusing anything that is not a regular file."""
    if os.path.lexists(lock_path) and not os.path.isfile(lock_path):
        raise Refused(1, "error: the lock beside the settings file is not a regular file; "
                         "nothing changed")
    fd = os.open(lock_path, os.O_WRONLY | os.O_APPEND | os.O_CREAT | os.O_NONBLOCK, 0o600)
    return os.fdopen(fd, "a")


def run(list_path, settings_path):
    # JSON has no comments, so the rules this script owns are recorded beside the settings file it
    # was given. The record and the pending claim are named after that file; the lock is the
    # folder's.
    state_path, pending_path, lock_path, default_name = sidecar_paths(settings_path)
    config_dir = os.path.dirname(settings_path) or "."
    # The settings file itself is resolved, so a link to it is written through, not replaced.
    target = os.path.realpath(settings_path)
    if not distinct([list_path, target, state_path, pending_path, lock_path]):
        raise Refused(1, "error: the list, the settings file and the files kept beside it must be "
                         "different files; nothing changed")
    # A missing list changes nothing, so deleting it by accident never quietly unblocks a folder.
    # Its path is not printed: it can sit under a private folder.
    if not os.path.lexists(list_path):
        raise Refused(2, "not set up: no list at the list path; no folders are blocked")

    os.makedirs(config_dir, exist_ok=True)
    notes = []
    checkpoint("before-lock")
    # Two runs at once could each read the record before the other writes it. Only this script
    # takes the lock; other writers to the settings file are caught by the compare in publish().
    with open_lock(lock_path) as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        checkpoint("after-lock")
        # The list is read under the lock, so a run never applies a list that changed while it
        # waited.
        folders, warnings = read_folders(list_path)
        wanted = [r for _, folder in folders for r in rules_for(folder)]
        live = {os.path.realpath(p) for p in (list_path, target, state_path, pending_path)}
        sweep_stale_temps({config_dir, os.path.dirname(target)}, live)
        notes += recover(pending_path, state_path, target)
        managed_before, record_notes = read_managed(state_path, target, default_name)
        notes += record_notes
        claims = sorted(managed_before or ())
        for _ in range(ATTEMPTS):
            snapshot, settings, info = read_settings(target)
            deny = list(settings.get("permissions", {}).get("deny", []))
            # A claim to a rule seen gone on any read is given up, and the record says so at
            # once, so a rule the user writes back later is never removed as the script's.
            present = [r for r in claims if r in deny]
            if present != claims:
                claims = present
                write_atomically(state_path, record_text(target, claims), "the ownership record")
            new_deny, managed_now = reconcile(deny, claims, wanted)
            if new_deny == deny:
                # Nothing to change in the settings, so nothing is written over them, whatever
                # their formatting, and a busy file never blocks the run.
                if managed_before is None or set(managed_now) != set(claims):
                    write_atomically(state_path, record_text(target, managed_now),
                                     "the ownership record")
                break
            settings.setdefault("permissions", {})["deny"] = new_deny
            data = (json.dumps(settings, indent=2, allow_nan=False) + "\n").encode("utf-8")
            if publish((settings_path, target, state_path, pending_path), snapshot, data, info,
                       managed_now):
                break
        else:
            raise Refused(3, "error: the settings file changed while running; nothing changed, "
                             "rerun")

    # Reported only now, so a refused run never says what it did not do.
    for line in notes + warnings:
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
