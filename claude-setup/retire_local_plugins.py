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


def synced_manifests(config):
    """{name: [plugin.json, ...]} for the account's plugin copies on disk."""
    found = {}
    for path in glob.glob(os.path.join(glob.escape(config), "plugins", "synced", "*", "*",
                                       ".claude-plugin", "plugin.json")):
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


def check_account(plugins, manifests):
    """Refuse unless every required plugin is listed as synced and its copy is on disk."""
    ids = {p.get("id") for p in plugins}
    for name in REQUIRED:
        copies = manifests.get(name, [])
        if len(copies) > 1:
            raise Refused(1, f"refused: more than one copy of {name} is in the synced folder, so "
                             f"which one is current is unclear; nothing changed")
        manifest = copies[0] if copies else None
        if f"{name}@synced" not in ids or manifest is None:
            raise Refused(1, f"refused: {name} from your claude.ai account is not on this machine "
                             f"yet; add it on the account, start a session, and rerun. Nothing "
                             f"changed")
        print(f"account copy: {name} {manifest.get('version', '?')}")
    local = next((p for p in plugins if p.get("id") == "superpowers" + OFFICIAL), None)
    if local is not None:
        theirs = manifests["superpowers"][0].get("repository")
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
        print("ok: retired " + ", ".join([" ".join(c[1:4]) for c in calls] + links))
    return 0


def main(argv):
    try:
        return run(argv[0], argv[1:])
    except Refused as refusal:
        print(refusal, file=sys.stderr)
        return refusal.code


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
