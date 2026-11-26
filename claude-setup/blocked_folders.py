"""Turn this machine's list of private folders into Claude Code deny rules.

Run by blocked-folders.sh as `python3 blocked_folders.py LIST SETTINGS`; see that script for the
list's format and the exit codes.
"""
import json, os, sys, tempfile

# Set by main(); the helpers below read them.
list_path = settings_path = state_path = ""


def rules_for(folder):
    # An absolute path takes a leading // in a rule; the path already supplies one slash.
    # Measured on Claude Code 2.1.322: this form blocks paths with spaces (REFERENCE.md).
    return [f"Read(/{folder}/**)", f"Edit(/{folder}/**)"]


def read_folders():
    # strip() also drops the \r of a CRLF line; a trailing slash would give a rule with //**.
    with open(list_path, encoding="utf-8") as f:
        lines = [line.strip() for line in f]
    folders = []
    for line in lines:
        if not line or line.startswith("#"):
            continue
        folder = line.rstrip("/")
        # A relative or ~ path would make a rule that matches nothing, so blocking would look done.
        if not folder.startswith("/"):
            print(f"warning: skipped, not an absolute path: {line}")
        elif folder not in folders:
            folders.append(folder)
    return folders


def fail(code, message):
    print(message)
    sys.exit(code)


def read_settings():
    # A broken settings.json disables every setting in it, so never write over one.
    if not os.path.exists(settings_path):
        return {"permissions": {"deny": []}}
    try:
        with open(settings_path, encoding="utf-8") as f:
            settings = json.load(f)
    except ValueError:
        fail(1, f"error: {settings_path} is not valid JSON; nothing changed")
    unusable = f"error: {settings_path} has no usable permissions.deny list; nothing changed"
    if not isinstance(settings, dict):
        fail(1, unusable)
    permissions = settings.setdefault("permissions", {})
    if not isinstance(permissions, dict):
        fail(1, unusable)
    if not isinstance(permissions.setdefault("deny", []), list):
        fail(1, unusable)
    return settings


def read_managed():
    # None means there is no record at all, which the caller must report: see below.
    if not os.path.exists(state_path):
        return None
    with open(state_path, encoding="utf-8") as f:
        return {line.rstrip("\n") for line in f if line.strip()}


def reconcile(deny, managed_before, wanted):
    """Drop what the last run wrote, then add the wanted rules. Returns (new deny, managed now).

    A wanted rule the user already wrote by hand stays theirs: it is not recorded as managed, so a
    later run never removes it.
    """
    users_own = [r for r in deny if r not in managed_before]
    managed_now = [r for r in wanted if r not in users_own]
    return users_own + managed_now, managed_now


def write_atomically(path, text):
    # Write beside the target and rename, so a crash never leaves a half-written settings.json.
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path) or ".", prefix=".blocked-folders.")
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(text)
    os.replace(tmp, path)


def checkpoint(stage):
    """A named point in a run. Does nothing; a test harness replaces it to act at that point."""


def main(argv):
    global list_path, settings_path, state_path
    list_path, settings_path = argv[0], argv[1]
    # JSON has no comments, so the rules this script owns are recorded beside settings.json.
    state_path = os.path.join(os.path.dirname(settings_path), "blocked-folders.rules")
    # A missing list changes nothing, so deleting it by accident never quietly unblocks a folder.
    if not os.path.isfile(list_path):
        fail(2, f"not set up: no list at {list_path}; no folders are blocked")
    folders = read_folders()
    if not folders:
        print("warning: the list is empty; no folders are blocked")
    for folder in folders:
        if not os.path.isdir(folder):
            # Still blocked: Drive may simply not have synced it to this machine yet.
            print(f"missing folder: {folder}")
    wanted = [r for folder in folders for r in rules_for(folder)]

    settings = read_settings()
    deny = settings["permissions"]["deny"]

    managed_before = read_managed()
    if managed_before is None:
        managed_before = set()
        # Without the record, a rule this script wrote looks like one the user wrote, and is never
        # removed. That fails safe, but it breaks the "replaces only its own rules" promise, so say so.
        if any(r in deny for r in wanted):
            print(f"warning: no record of the rules this script wrote ({state_path}); matching rules "
                  "already in settings.json are treated as yours and will not be removed")
    new_deny, managed_now = reconcile(deny, managed_before, wanted)
    for r in deny:
        if r not in new_deny:
            print(f"removed: {r}")
    for r in new_deny:
        if r not in deny:
            print(f"added: {r}")
    settings["permissions"]["deny"] = new_deny

    # The record goes first: if the run stops between the writes, an extra entry there is harmless,
    # while a missing one would make the new rules look hand-written.
    write_atomically(state_path, "".join(r + "\n" for r in managed_now))
    write_atomically(settings_path, json.dumps(settings, indent=2) + "\n")
    if folders:
        print(f"ok: {len(folders)} folders blocked")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
