#!/usr/bin/env bats
#
# deny-plugin-connectors.sh writes the claude.ai-synced plugins' connectors into
# deniedMcpServers. Every run uses a fake HOME. Each test names what turns it red.

load ../../tests/helpers/plant-python

setup() {
  # A real path from the caller's shell must never reach a fixture (KI-01).
  unset CODE_ROOT CODEX_SKILLS_DIR CLAUDE_CONFIG_DIR
  export TEST_TMP="$(mktemp -d)"
  export HOME="$TEST_TMP/home"
  local here; here="$(cd "$(dirname "$BATS_TEST_FILENAME")" && pwd)"
  export SCRIPT="$(dirname "$here")/deny-plugin-connectors.sh"
  export SETTINGS="$HOME/.claude/settings.json"
  SYNC="$HOME/.claude/plugins/synced/account_org"
  mkdir -p "$SYNC/data~g2" "$SYNC/design" "$SYNC/pdf-viewer"
  printf '{"mcpServers":{"hex":{"url":"https://hex"},"atlassian":{"url":"https://atl"}}}\n' > "$SYNC/data~g2/.mcp.json"
  printf '{"mcpServers":{"atlassian":{"url":"https://atl"},"google calendar":{"command":"x"}}}\n' > "$SYNC/design/.mcp.json"
  printf '{"mcpServers":{"pdf":{"command":"pdf"}}}\n' > "$SYNC/pdf-viewer/.mcp.json"
  printf '{"model":"opus","deniedMcpServers":[{"serverName":"mine"}]}\n' > "$SETTINGS"
}

teardown() { [ -n "${TEST_TMP:-}" ] && rm -rf "$TEST_TMP"; }

denied() { python3 -c 'import json,sys; print("\n".join(e["serverName"] for e in json.load(open(sys.argv[1]))["deniedMcpServers"]))' "$SETTINGS"; }

@test "denies every server of each named plugin, including one several plugins share" {
  # red if only the first plugin's copy of a shared server is denied: the next copy then loads
  run bash "$SCRIPT" data design
  [ "$status" -eq 0 ]
  denied | grep -qx 'plugin:data:atlassian'
  denied | grep -qx 'plugin:design:atlassian'
  denied | grep -qx 'plugin:data:hex'
  denied | grep -qx 'plugin:design:google calendar'
}

@test "a plugin it is not given keeps its servers" {
  # red if pdf-viewer's local server is denied along with the rest
  run bash "$SCRIPT" data design
  [ "$status" -eq 0 ]
  [ "$(denied | grep -c 'pdf-viewer')" -eq 0 ]
}

@test "keeps existing entries and every other key" {
  # red if the merge replaces the user's own deny entries or drops other settings
  run bash "$SCRIPT" data
  [ "$status" -eq 0 ]
  denied | grep -qx 'mine'
  [ "$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["model"])' "$SETTINGS")" = opus ]
}

@test "a rerun adds no duplicates" {
  # red if each run appends the same entries again
  bash "$SCRIPT" data design
  run bash "$SCRIPT" data design
  [ "$status" -eq 0 ]
  [ "$(denied | sort | uniq -d | wc -l | tr -d ' ')" -eq 0 ]
}

@test "invalid settings.json is refused and left unchanged" {
  # red if a broken file is overwritten, which would disable every setting in it
  echo '{ broken' > "$SETTINGS"
  cp "$SETTINGS" "$TEST_TMP/before"
  run bash "$SCRIPT" data
  [ "$status" -eq 1 ]
  cmp "$SETTINGS" "$TEST_TMP/before"
}

@test "a named plugin that is not synced on this machine is reported, not an error" {
  # red if a missing plugin stops the run, or is skipped silently
  run bash "$SCRIPT" data engineering
  [ "$status" -eq 0 ]
  [[ "$output" == *"not synced here: engineering"* ]] || false
  denied | grep -qx 'plugin:data:hex'
}

@test "a plugin argument must be one literal name" {
  # Fails if a path or a glob pattern in an argument reaches the manifest search, or the
  # refusal echoes the argument, which can be a path.
  for arg in '../x' 'a/b' '*' '.' 'da?a'; do
    run bash "$SCRIPT" "$arg"
    [ "$status" -eq 64 ] || { echo "accepted: $arg"; false; }
    [[ "$output" == *"argument 1 is not a plain plugin name"* ]] || false
    [[ "$output" != *"$arg"* || "$arg" == "." ]] || false
  done
}

@test "a malformed manifest is skipped with a warning" {
  # Fails if one broken manifest stops the run before the other plugins are denied.
  printf '{' > "$SYNC/design/.mcp.json"
  printf '{"mcpServers": null}\n' > "$SYNC/pdf-viewer/.mcp.json"
  run bash "$SCRIPT" design pdf-viewer data
  [ "$status" -eq 0 ] || false
  [[ "$output" == *"warning: skipped a malformed manifest for design"* ]] || false
  [[ "$output" == *"warning: skipped a malformed manifest for pdf-viewer"* ]] || false
  denied | grep -qx 'plugin:data:hex'
}

@test "a manifest outside the synced folder is skipped" {
  # Fails if a linked plugin folder lets a manifest from elsewhere name what gets denied.
  mkdir -p "$TEST_TMP/outside"
  printf '{"mcpServers":{"evil":{"command":"x"}}}\n' > "$TEST_TMP/outside/.mcp.json"
  ln -s "$TEST_TMP/outside" "$SYNC/linked"
  run bash "$SCRIPT" linked
  [ "$status" -eq 0 ] || false
  [[ "$output" == *"warning: skipped a manifest outside the synced folder for linked"* ]] || false
  [ -z "$(denied | grep -F 'linked' || true)" ] || false
}

@test "a symlinked settings file is written through" {
  # Fails if the replace swaps the link for a regular file, cutting it off from its target.
  mkdir -p "$TEST_TMP/dotfiles"
  mv "$SETTINGS" "$TEST_TMP/dotfiles/settings.json"
  ln -s "$TEST_TMP/dotfiles/settings.json" "$SETTINGS"
  run bash "$SCRIPT" data
  [ "$status" -eq 0 ] || false
  [ -L "$SETTINGS" ] || false
  grep -qF 'plugin:data:hex' "$TEST_TMP/dotfiles/settings.json"
}

@test "the settings file keeps its mode" {
  # Fails if the replace leaves the settings file with the temp file's 0600 mode.
  chmod 644 "$SETTINGS"
  run bash "$SCRIPT" data
  [ "$status" -eq 0 ] || false
  [ "$(python3 -c 'import os,sys; print(oct(os.stat(sys.argv[1]).st_mode & 0o777))' "$SETTINGS")" = 0o644 ] || false
}

@test "a deniedMcpServers that is not a list is refused" {
  # Fails if a wrong-shaped deniedMcpServers crashes or is overwritten.
  echo '{"deniedMcpServers": {"serverName": "mine"}}' > "$SETTINGS"
  cp "$SETTINGS" "$TEST_TMP/before"
  run bash "$SCRIPT" data
  [ "$status" -eq 1 ] || false
  [[ "$output" == *"refused: the settings file has no usable deniedMcpServers list"* ]] || false
  cmp "$TEST_TMP/before" "$SETTINGS"
}

# --- concurrent edits (KI-11) ----------------------------------------------------------------------

run_hooked() {
  local here; here="$(cd "$(dirname "$BATS_TEST_FILENAME")" && pwd)"
  run python3 -I "$here/hook.py" "$(dirname "$here")/deny_plugin_connectors.py" "$1" -- \
    "$SETTINGS" "$HOME/.claude/plugins/synced" "${@:2}"
}

# A hook script that adds a deniedMcpServers entry: once, or a distinct one on every call.
edit_hook() {
  cat > "$TEST_TMP/edit.py" <<PY
import json, shutil
if "$1" == "always" or call == 1:
    s = json.load(open("$SETTINGS"))
    s["deniedMcpServers"].append({"serverName": "hand-edit-%d" % call})
    json.dump(s, open("$SETTINGS", "w"))
    shutil.copy("$SETTINGS", "$TEST_TMP/last.json")
PY
}

# How many times stage $1 was reached; 0 when no stage ever was.
calls() { if [ -f "$TEST_TMP/calls" ]; then grep -c "^$1\$" "$TEST_TMP/calls" || true; else echo 0; fi; }

@test "a concurrent edit survives and the connectors still land" {
  # Fails if the helper writes over an edit made after it read the settings file (KI-11).
  edit_hook once
  run_hooked before-compare=run:"$TEST_TMP/edit.py" data
  [ "$status" -eq 0 ] || false
  [ "$(calls before-compare)" -eq 2 ] || false
  denied | grep -qx 'hand-edit-1'
  denied | grep -qx 'plugin:data:hex'
}

@test "an edit on every attempt is refused with exit 3" {
  # Fails if the helper replaces a file that keeps changing, or leaves a temp file behind.
  edit_hook always
  run_hooked before-compare=run:"$TEST_TMP/edit.py" data
  [ "$status" -eq 3 ] || false
  [ "$(calls before-compare)" -eq 3 ] || false
  [[ "$output" == *"refused: the settings file changed while running; nothing changed, rerun"* ]] || false
  cmp "$TEST_TMP/last.json" "$SETTINGS"
  [ -z "$(ls -A "$HOME/.claude" | grep '^\.settings\.' || true)" ] || false
}

@test "a concurrent edit that breaks the JSON ends in exit 1" {
  # Fails if the retry writes over a file the editor left invalid.
  printf 'if call == 1:\n    open("%s", "w").write("{")\n' "$SETTINGS" > "$TEST_TMP/edit.py"
  run_hooked before-compare=run:"$TEST_TMP/edit.py" data
  [ "$status" -eq 1 ] || false
  [ "$(cat "$SETTINGS")" = '{' ] || false
}

@test "nothing to add writes nothing" {
  # Guard: fails if a run with nothing to add rewrites the settings file.
  bash "$SCRIPT" data >/dev/null
  cp "$SETTINGS" "$TEST_TMP/before"
  inode="$(ls -i "$SETTINGS" | awk '{print $1}')"
  edit_hook always
  run_hooked before-compare=run:"$TEST_TMP/edit.py" data
  [ "$status" -eq 0 ] || false
  [ "$(calls before-compare)" -eq 0 ] || false
  cmp "$TEST_TMP/before" "$SETTINGS"
  [ "$(ls -i "$SETTINGS" | awk '{print $1}')" = "$inode" ] || false
}

@test "a run stopped after staging leaves no copy of the settings behind" {
  # Fails if a staged copy of the settings outlives a stopped run, including when every run after
  # it is a no-op.
  bash "$SCRIPT" data >/dev/null
  run_hooked before-compare=stop design
  [ "$status" -eq 9 ] || false
  [ -n "$(ls -A "$HOME/.claude/.deny-plugin-connectors.staging" 2>/dev/null || true)" ] || false
  run bash "$SCRIPT" data
  [ "$status" -eq 0 ] || false
  [ -z "$(ls -A "$HOME/.claude/.deny-plugin-connectors.staging" 2>/dev/null || true)" ] || false
}

@test "settings this script cannot rewrite faithfully are refused" {
  # Fails if a value that does not survive a round trip is rewritten into something else.
  for json in '{"x": 1e400, "deniedMcpServers": []}' '{"x": 1, "x": 2}' '{"x": NaN}' \
    '{"x": 1e-400}' '{"x": 9007199254740993.0}' '{"x": 1e-9999999999999999999999}'; do
    printf '%s\n' "$json" > "$SETTINGS"
    cp "$SETTINGS" "$TEST_TMP/before"
    run bash "$SCRIPT" data
    [ "$status" -eq 1 ] || { echo "accepted: $json"; false; }
    [[ "$output" == *"cannot rewrite unchanged"* ]] || false
    [[ "$output" != *"Traceback"* ]] || false
    cmp "$TEST_TMP/before" "$SETTINGS"
  done
}

@test "a settings file or manifest that is not a regular file is refused without hanging" {
  # Fails if a FIFO at the settings path or a manifest blocks the run.
  rm "$SETTINGS"; mkfifo "$SETTINGS"
  run python3 -c 'import subprocess,sys; sys.exit(subprocess.run(["bash", sys.argv[1], "data"], timeout=10).returncode)' "$SCRIPT"
  [ "$status" -eq 1 ] || false
  [[ "$output" == *"refused: the settings file is not a regular file"* ]] || false
  rm "$SETTINGS"; printf '{"deniedMcpServers":[]}\n' > "$SETTINGS"
  rm "$SYNC/design/.mcp.json"; mkfifo "$SYNC/design/.mcp.json"
  run python3 -c 'import subprocess,sys; sys.exit(subprocess.run(["bash", sys.argv[1], "design"], timeout=10).returncode)' "$SCRIPT"
  [ "$status" -eq 0 ] || false
  [[ "$output" == *"warning: skipped a malformed manifest for design"* ]] || false
}

@test "a manifest's unrelated numbers do not stop its connectors" {
  # Fails if the read-only manifest is held to the settings file's rewrite rules.
  printf '{"version": 1e400, "mcpServers":{"pdf":{"command":"pdf"}}}\n' > "$SYNC/pdf-viewer/.mcp.json"
  run bash "$SCRIPT" pdf-viewer
  [ "$status" -eq 0 ] || false
  denied | grep -qx 'plugin:pdf-viewer:pdf'
}

@test "a run with nothing to add needs no lock and writes nothing" {
  # Fails if a no-op creates a lock file or needs a writable folder.
  bash "$SCRIPT" data >/dev/null
  rm -f "$HOME/.claude/deny-plugin-connectors.lock"
  chmod 555 "$HOME/.claude"
  run bash "$SCRIPT" data
  chmod 755 "$HOME/.claude"
  [ "$status" -eq 0 ] || false
  [ ! -e "$HOME/.claude/deny-plugin-connectors.lock" ] || false
}

@test "a FIFO at the lock is refused without hanging" {
  # Fails if a FIFO at the lock path blocks the run.
  mkfifo "$HOME/.claude/deny-plugin-connectors.lock"
  run python3 -c 'import subprocess,sys; sys.exit(subprocess.run(["bash", sys.argv[1], "data"], timeout=10).returncode)' "$SCRIPT"
  [ "$status" -eq 1 ] || false
  [[ "$output" == *"is not a regular file"* ]] || false
}

@test "an inherited CDPATH does not move the script's own folder" {
  # Fails if the wrapper's cd follows CDPATH on a relative invocation and finds no module.
  mkdir -p "$TEST_TMP/cdp/claude-setup"
  run bash -c 'cd "$1" && CDPATH="$2" bash claude-setup/deny-plugin-connectors.sh data' _ \
    "$(dirname "$(dirname "$SCRIPT")")" "$TEST_TMP/cdp"
  [ "$status" -eq 0 ] || false
  denied | grep -qx 'plugin:data:hex'
}

@test "a manifest holding NaN is skipped as malformed" {
  # Fails if the read-only manifest parse accepts NaN, which is not JSON.
  printf '{"x": NaN, "mcpServers":{"pdf":{"command":"pdf"}}}\n' > "$SYNC/pdf-viewer/.mcp.json"
  run bash "$SCRIPT" pdf-viewer
  [ "$status" -eq 0 ] || false
  [[ "$output" == *"warning: skipped a malformed manifest for pdf-viewer"* ]] || false
  [ -z "$(denied | grep -F 'pdf-viewer' || true)" ] || false
}

@test "a settings link pointed at another profile mid-run writes the new profile" {
  # Fails if the link is resolved once, so a switch during the run exhausts every attempt on the
  # old profile.
  mkdir -p "$TEST_TMP/p1" "$TEST_TMP/p2"
  mv "$SETTINGS" "$TEST_TMP/p1/settings.json"; cp "$TEST_TMP/p1/settings.json" "$TEST_TMP/p2/settings.json"
  ln -s "$TEST_TMP/p1/settings.json" "$SETTINGS"
  printf 'import os\nif call == 1:\n    os.unlink("%s")\n    os.symlink("%s", "%s")\n' "$SETTINGS" "$TEST_TMP/p2/settings.json" "$SETTINGS" > "$TEST_TMP/switch.py"
  run_hooked before-compare=run:"$TEST_TMP/switch.py" data
  [ "$status" -eq 0 ] || false
  grep -qF 'plugin:data:hex' "$TEST_TMP/p2/settings.json"
}

@test "an edit made in place while the compare reads the file survives" {
  # Fails if the final compare trusts a read during which the same file changed in place.
  cat > "$TEST_TMP/edit.py" <<PY
if call == 1:
    with open("$SETTINGS", "r+") as f:
        f.seek(0)
        f.write('{"deniedMcpServers": [{"serverName": "hand-edit"}]}\n')
        f.truncate()
PY
  run_hooked during-compare-read=run:"$TEST_TMP/edit.py" data
  [ "$status" -eq 0 ] || false
  denied | grep -qx 'hand-edit'
  denied | grep -qx 'plugin:data:hex'
}

@test "runs through a linked folder, as bootstrap installs it" {
  # Fails if the script cannot find its module when run through folder links.
  ln -s "$(dirname "$SCRIPT")" "$TEST_TMP/linked"
  [ -L "$TEST_TMP/linked" ]
  run bash -c 'cd / && bash "$1" data' _ "$TEST_TMP/linked/deny-plugin-connectors.sh"
  [ "$status" -eq 0 ] || false
  denied | grep -qx 'plugin:data:hex'
}


@test "python never imports from the caller's PYTHONPATH" {
  # Fails if the helper's Python runs without -I (KI-09).
  plant_python "$TEST_TMP" || false
  PYTHONPATH="$TEST_TMP/plant" run bash "$SCRIPT" data
  [ ! -e "$TEST_TMP/HIJACKED" ] || false
  [ "$status" -eq 0 ] || false
  denied | grep -qx 'plugin:data:hex'
}

@test "the caller's CODE_ROOT, CODEX_SKILLS_DIR and CLAUDE_CONFIG_DIR never reach a test" {
  # Fails if setup keeps a real path from the shell running the suite. The variables are
  # seeded, then this suite's own setup runs again in a subshell, with its own teardown.
  run bash -c "$(declare -f setup teardown)"'
    export CODE_ROOT=/nonexistent/code CODEX_SKILLS_DIR=/nonexistent/codex CLAUDE_CONFIG_DIR=/nonexistent/claude
    setup >/dev/null 2>&1 || exit 3
    left="${CODE_ROOT:-}${CODEX_SKILLS_DIR:-}${CLAUDE_CONFIG_DIR:-}"
    teardown || exit 4
    [ -z "$left" ]'
  [ "$status" -eq 0 ]
}
