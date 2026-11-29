"""Set "autoUpdates": true in ~/.claude.json without printing the file.

Run by set-auto-updates.sh as `python3 -I set_auto_updates.py PATH`; see that script for the
exit codes. Only the one key changes; the file is replaced atomically and stays private.
"""
import contextlib
import json
import os
import sys
import tempfile


def main(argv):
    path = argv[1]
    try:
        with open(path, "rb") as f:
            snapshot = f.read()
        data = json.loads(snapshot)
    except FileNotFoundError:
        print(f"not set up: no {os.path.basename(path)} yet; start Claude Code once, then rerun")
        return 2
    except (OSError, ValueError):
        # The message names the problem, never the content.
        print("refused: the file is not readable JSON; nothing changed")
        return 1
    if not isinstance(data, dict):
        print("refused: the file is not a JSON object; nothing changed")
        return 1
    if data.get("autoUpdates") is True:
        print("ok: autoUpdates was already on")
        return 0
    data["autoUpdates"] = True
    tmp = None
    try:
        # mkstemp creates the file 0600, so the account's state is never readable by others.
        fd, tmp = tempfile.mkstemp(dir=os.path.dirname(os.path.abspath(path)), prefix=".claude.json.")
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(data, f, indent=2)
            f.write("\n")
        # Claude Code writes this file too; replacing it after it changed would lose that write.
        with open(path, "rb") as f:
            if f.read() != snapshot:
                print("refused: the file changed while this ran; nothing changed, rerun")
                return 3
        os.replace(tmp, path)
        tmp = None
    except OSError:
        print("refused: the file could not be replaced; nothing changed")
        return 1
    finally:
        if tmp is not None:
            with contextlib.suppress(OSError):
                os.unlink(tmp)
    print("ok: autoUpdates is on")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
