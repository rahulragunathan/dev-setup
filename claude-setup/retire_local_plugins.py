"""Retire local plugin installs once the claude.ai account's synced copies are on this machine.

Run by retire-local-plugins.sh as `python3 -I retire_local_plugins.py CONFIG [--dry-run]`; see
that script for what it removes and its exit codes.
"""
import glob
import json
import os
import subprocess
import sys

# The account plugins this machine must have before anything local is removed.
REQUIRED = ("dev-skills", "drawio", "superpowers")
OFFICIAL = "@claude-plugins-official"


class Refused(Exception):
    """Stop the run with an exit code and a message; the caller prints it."""

    def __init__(self, code, message):
        super().__init__(message)
        self.code = code


def listing(*args):
    """Parse a `claude ... --json` listing; refuse rather than read a failure as empty."""
    try:
        run = subprocess.run(["claude", *args], capture_output=True, text=True,
                             stdin=subprocess.DEVNULL)
        if run.returncode != 0:
            raise ValueError
        data = json.loads(run.stdout)
        if not isinstance(data, list) or not all(isinstance(x, dict) for x in data):
            raise ValueError
        return data
    except FileNotFoundError:
        raise Refused(1, "refused: claude is not on PATH; nothing changed")
    except ValueError:
        raise Refused(1, f"refused: cannot read `claude {' '.join(args)}`; nothing changed")


def stale_dirs(account):
    """Folder names the sync lists as stale in an account folder's manifest.json."""
    try:
        with open(os.path.join(account, "manifest.json"), encoding="utf-8") as f:
            listed = json.load(f).get("staleDirs", [])
    except (OSError, ValueError, AttributeError):
        return set()
    return {d for d in listed if isinstance(d, str)}


def synced_manifests(config):
    """{name: [plugin.json, ...]} for the account's current plugin copies on disk.

    The sync keeps an older release's folder beside the new one and lists it as stale, so those
    folders are left out."""
    found = {}
    for account in glob.glob(os.path.join(glob.escape(config), "plugins", "synced", "*", "")):
        stale = stale_dirs(account)
        for path in glob.glob(os.path.join(glob.escape(account), "*", ".claude-plugin", "plugin.json")):
            if os.path.basename(os.path.dirname(os.path.dirname(path))) in stale:
                continue
            try:
                with open(path, encoding="utf-8") as f:
                    data = json.load(f)
            except (OSError, ValueError):
                continue
            if isinstance(data, dict) and isinstance(data.get("name"), str):
                found.setdefault(data["name"], []).append(data)
    return found


def local_manifest(item):
    try:
        with open(os.path.join(item["installPath"], ".claude-plugin", "plugin.json"),
                  encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError, KeyError, TypeError):
        return None


def account_copy(plugins, manifests, name):
    """The manifest of the synced copy in use: the install path the CLI lists, when it lists one
    (a local install of the same name hides it), else the one current copy on disk."""
    item = next((p for p in plugins if p.get("id") == f"{name}@synced"), None)
    if item is None:
        return None
    listed = local_manifest(item) if item.get("installPath") else None
    if isinstance(listed, dict):
        return listed
    copies = manifests.get(name, [])
    if len(copies) > 1:
        raise Refused(1, f"refused: more than one copy of {name} is in the synced folder, so "
                         f"which one is current is unclear; nothing changed")
    return copies[0] if copies else None


def check_account(plugins, manifests):
    """Refuse unless every required plugin is listed as synced and its copy is on disk."""
    chosen = {}
    for name in REQUIRED:
        manifest = account_copy(plugins, manifests, name)
        if manifest is None:
            raise Refused(1, f"refused: {name} from your claude.ai account is not on this machine "
                             f"yet; add it on the account, start a session, and rerun. Nothing "
                             f"changed")
        chosen[name] = manifest
        print(f"account copy: {name} {manifest.get('version', '?')}")
    local = next((p for p in plugins if p.get("id") == "superpowers" + OFFICIAL), None)
    if local is not None:
        theirs = chosen["superpowers"].get("repository")
        ours = (local_manifest(local) or {}).get("repository")
        if not theirs or theirs != ours:
            raise Refused(1, f"refused: the account's superpowers is from {theirs!r} and the "
                             f"local one from {ours!r}; nothing changed")


def plan(config, plugins, markets):
    """Return (CLI calls, links to remove, notes), touching only what setup installed."""
    calls, links, notes = [], [], []
    legacy_link = os.path.join(config, "dev-skills")
    for m in markets:
        if (m.get("name") == "dev-skills" and m.get("source") == "directory"
                and m.get("path") == legacy_link):
            calls.append(["plugin", "marketplace", "remove", "dev-skills", "--scope", "user"])
    target = os.path.realpath(legacy_link)
    if os.path.islink(legacy_link) and target.endswith(os.sep + os.path.join("Plugins", "dev-skills")):
        links.append(legacy_link)
    for p in plugins:
        pid, scope = p.get("id", ""), p.get("scope")
        if pid == "localclaude@localclaude-marketplace" and scope == "user":
            calls.append(["plugin", "uninstall", pid, "--scope", "user"])
        if not pid.endswith(OFFICIAL) or scope != "user":
            continue
        if pid == "superpowers" + OFFICIAL or p.get("enabled") is False:
            calls.append(["plugin", "uninstall", pid, "--scope", "user"])
        else:
            notes.append(f"kept: {pid} is enabled; install it on the account to retire it here")
    if any(m.get("name") == "localclaude-marketplace" for m in markets):
        calls.append(["plugin", "marketplace", "remove", "localclaude-marketplace", "--scope", "user"])
    lc = os.path.join(config, "localclaude-plugins")
    if os.path.islink(lc):
        links.append(lc)
    return calls, links, notes


def label(call):
    """A CLI call for the summary, without the `plugin` word and the `--scope user` every call ends in."""
    words = call[1:]
    return " ".join(words[:-2] if words[-2:] == ["--scope", "user"] else words)


def run(config, args):
    if args not in ([], ["--dry-run"]):
        raise Refused(64, "usage: retire-local-plugins.sh [--dry-run]")
    dry_run = args == ["--dry-run"]
    plugins = listing("plugin", "list", "--json")
    markets = listing("plugin", "marketplace", "list", "--json")
    check_account(plugins, synced_manifests(config))
    calls, links, notes = plan(config, plugins, markets)
    for note in notes:
        print(note)
    if not calls and not links:
        print("ok: nothing local to retire")
        return 0
    for call in calls:
        if dry_run:
            print("would run: claude " + " ".join(call))
            continue
        try:
            failed = subprocess.run(["claude", *call], stdin=subprocess.DEVNULL).returncode != 0
        except FileNotFoundError:
            failed = True
        if failed:
            raise Refused(1, f"refused: `claude {' '.join(call)}` failed; stopped there")
    for link in links:
        if dry_run:
            print(f"would remove the link {link}")
        else:
            os.unlink(link)
    if dry_run:
        print("ok: dry run, nothing changed")
    else:
        print("ok: retired " + ", ".join([label(c) for c in calls] + links))
    return 0


def main(argv):
    try:
        return run(argv[0], argv[1:])
    except Refused as refusal:
        print(refusal, file=sys.stderr)
        return refusal.code


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
