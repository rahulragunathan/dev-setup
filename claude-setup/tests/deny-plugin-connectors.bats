#!/usr/bin/env bats
#
# deny-plugin-connectors.sh writes the connectors of every claude.ai-synced plugin, except the
# ones passed with --keep, into deniedMcpServers. The synced plugins come from
# `claude plugin list --json`, faked here. Every run uses a fake HOME. Each test names what
# turns it red.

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
  # The fake claude prints $LIST for `plugin list --json`; FAKE_CLAUDE_FAIL makes it fail.
  export LIST="$TEST_TMP/list.json"
  mkdir -p "$TEST_TMP/bin"
  printf '#!/bin/sh\n[ -z "${FAKE_CLAUDE_FAIL:-}" ] || exit 1\n[ "$*" = "plugin list --json" ] && cat "$LIST"\n' > "$TEST_TMP/bin/claude"
  chmod +x "$TEST_TMP/bin/claude"
  export PATH="$TEST_TMP/bin:$PATH"
  synced data "$SYNC/data~g2" design "$SYNC/design" pdf-viewer "$SYNC/pdf-viewer"
}

teardown() { [ -n "${TEST_TMP:-}" ] && rm -rf "$TEST_TMP"; }

# synced NAME PATH...: write the plugin list as the real CLI prints it, plus one local plugin.
synced() {
  python3 -c '
import json, sys
out, pairs = sys.argv[1], sys.argv[2:]
items = [{"id": "local-one@claude-plugins-official", "version": "1.0.0", "scope": "user",
          "enabled": False, "installPath": "/nonexistent"}]
items += [{"id": n + "@synced", "version": "1.0.0", "scope": "synced", "enabled": True,
           "installPath": p} for n, p in zip(pairs[::2], pairs[1::2])]
json.dump(items, open(out, "w"))' "$LIST" "$@"
}

denied() { python3 -c 'import json,sys; print("\n".join(e["serverName"] for e in json.load(open(sys.argv[1]))["deniedMcpServers"]))' "$SETTINGS"; }

@test "denies every server of every synced plugin, including one several plugins share" {
  # red if only the first plugin's copy of a shared server is denied: the next copy then loads
  run bash "$SCRIPT" --keep pdf-viewer
  [ "$status" -eq 0 ] || false
  denied | grep -qx 'plugin:data:atlassian'
  denied | grep -qx 'plugin:design:atlassian'
  denied | grep -qx 'plugin:data:hex'
  denied | grep -qx 'plugin:design:google calendar'
}

@test "a kept plugin gets no deny" {
  # red if pdf-viewer's server is denied though it is kept
  run bash "$SCRIPT" --keep pdf-viewer
  [ "$status" -eq 0 ] || false
  [ "$(denied | grep -c 'pdf-viewer')" -eq 0 ] || false
}

@test "keeps existing entries and every other key" {
  # red if the merge replaces the user's own deny entries or drops other settings
  run bash "$SCRIPT"
  [ "$status" -eq 0 ] || false
  denied | grep -qx 'mine'
  [ "$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["model"])' "$SETTINGS")" = opus ]
}

@test "a rerun adds no duplicates" {
  # red if each run appends the same entries again
  bash "$SCRIPT" --keep pdf-viewer
  run bash "$SCRIPT" --keep pdf-viewer
  [ "$status" -eq 0 ] || false
  [ "$(denied | sort | uniq -d | wc -l | tr -d ' ')" -eq 0 ] || false
}

@test "invalid settings.json is refused and left unchanged" {
  # red if a broken file is overwritten, which would disable every setting in it
  echo '{ broken' > "$SETTINGS"
  cp "$SETTINGS" "$TEST_TMP/before"
  run bash "$SCRIPT"
  [ "$status" -eq 1 ] || false
  cmp "$SETTINGS" "$TEST_TMP/before"
}

@test "a --keep that names no synced plugin is reported" {
  # Fails if a mistyped --keep passes silently, which would deny the plugin meant to be kept.
  run bash "$SCRIPT" --keep pdf-veiwer
  [ "$status" -eq 0 ] || false
  [[ "$output" == *"warning: --keep pdf-veiwer names no synced plugin"* ]] || false
}

@test "a --keep value must be one literal name, and nothing else is accepted" {
  # Fails if a path or a glob reaches the run, or a stray argument is taken as a plugin.
  for arg in '../x' 'a/b' '*' '.' 'da?a'; do
    run bash "$SCRIPT" --keep "$arg"
    [ "$status" -eq 64 ] || { echo "accepted: $arg"; false; }
    [[ "$output" == *"not a plain plugin name: $arg"* ]] || false
  done
  run bash "$SCRIPT" data
  [ "$status" -eq 64 ] || false
  run bash "$SCRIPT" --keep
  [ "$status" -eq 64 ] || false
}

@test "the plugin list is the inventory, so a plugin that is not synced is never denied" {
  # Fails if a local, non-synced plugin's servers are denied, or a synced one is missed.
  run bash "$SCRIPT" --keep pdf-viewer
  [ "$status" -eq 0 ] || false
  [ -z "$(denied | grep -F 'local-one' || true)" ] || false
  [ "$(denied | grep -c '^plugin:')" -eq 4 ] || false
}

@test "a missing or unreadable plugin list changes nothing" {
  # Fails if a failed `claude plugin list` is read as an empty list and the run carries on.
  cp "$SETTINGS" "$TEST_TMP/before"
  FAKE_CLAUDE_FAIL=1 run bash "$SCRIPT"
  [ "$status" -eq 1 ] || false
  [[ "$output" == *"refused: cannot read the plugin list"* ]] || false
  printf 'not json' > "$LIST"
  run bash "$SCRIPT"
  [ "$status" -eq 1 ] || false
  cmp "$SETTINGS" "$TEST_TMP/before"
}

@test "an empty plugin list adds nothing" {
  # Guard: fails if a machine with no synced plugins has its settings rewritten.
  synced
  cp "$SETTINGS" "$TEST_TMP/before"
  run bash "$SCRIPT"
  [ "$status" -eq 0 ] || false
  cmp "$SETTINGS" "$TEST_TMP/before"
}

@test "servers declared without the wrapper, inline, by file or in a list are all denied" {
  # Fails if a server is missed because the plugin declares it in another of the forms
  # Claude Code accepts (KI-17 is the wrapperless one).
  mkdir -p "$SYNC/bare" "$SYNC/inline/.claude-plugin" "$SYNC/byfile/.claude-plugin" "$SYNC/listed/.claude-plugin"
  printf '{"barehost":{"command":"x"}}\n' > "$SYNC/bare/.mcp.json"
  printf '{"name":"inline","mcpServers":{"inl":{"command":"x"}}}\n' > "$SYNC/inline/.claude-plugin/plugin.json"
  printf '{"name":"byfile","mcpServers":"./servers.json"}\n' > "$SYNC/byfile/.claude-plugin/plugin.json"
  printf '{"mcpServers":{"filed":{"command":"x"}}}\n' > "$SYNC/byfile/servers.json"
  printf '{"name":"listed","mcpServers":["./a.json",{"lst2":{"command":"x"}}]}\n' > "$SYNC/listed/.claude-plugin/plugin.json"
  printf '{"lst1":{"command":"x"}}\n' > "$SYNC/listed/a.json"
  synced bare "$SYNC/bare" inline "$SYNC/inline" byfile "$SYNC/byfile" listed "$SYNC/listed"
  run bash "$SCRIPT"
  [ "$status" -eq 0 ] || false
  for e in plugin:bare:barehost plugin:inline:inl plugin:byfile:filed plugin:listed:lst1 plugin:listed:lst2; do
    denied | grep -qx "$e" || { echo "missing $e"; false; }
  done
}

@test "a server file named outside its plugin stops the run, naming the plugin" {
  # Fails if plugin.json can make the helper read a file outside the plugin's own folder,
  # by a ../ path or through a symlink.
  mkdir -p "$SYNC/escape/.claude-plugin" "$TEST_TMP/outside"
  printf '{"mcpServers":{"evil":{"command":"x"}}}\n' > "$TEST_TMP/outside/x.json"
  for ref in '../../../../../outside/x.json' './link.json'; do
    rm -f "$SYNC/escape/link.json"; ln -s "$TEST_TMP/outside/x.json" "$SYNC/escape/link.json"
    printf '{"name":"escape","mcpServers":"%s"}\n' "$ref" > "$SYNC/escape/.claude-plugin/plugin.json"
    synced escape "$SYNC/escape"
    cp "$SETTINGS" "$TEST_TMP/before"
    run bash "$SCRIPT"
    [ "$status" -eq 1 ] || { echo "accepted $ref"; false; }
    [[ "$output" == *"escape"* ]] || false
    cmp "$SETTINGS" "$TEST_TMP/before"
  done
}

@test "keeping a plugin later reports its earlier denies and leaves them" {
  # Fails if a second run with a new --keep removes entries, or says nothing about them.
  bash "$SCRIPT" >/dev/null
  run bash "$SCRIPT" --keep data
  [ "$status" -eq 0 ] || false
  denied | grep -qx 'plugin:data:hex'
  [[ "$output" == *"plugin:data:hex"* && "$output" == *"kept"* ]] || false
}

@test "a malformed manifest is skipped with a warning" {
  # Fails if one broken manifest stops the run before the other plugins are denied.
  printf '{' > "$SYNC/design/.mcp.json"
  printf '{"mcpServers": null}\n' > "$SYNC/pdf-viewer/.mcp.json"
  run bash "$SCRIPT"
  [ "$status" -eq 0 ] || false
  [[ "$output" == *"warning: skipped a malformed manifest for design"* ]] || false
  [[ "$output" == *"warning: skipped a malformed manifest for pdf-viewer"* ]] || false
  denied | grep -qx 'plugin:data:hex'
}

@test "a plugin folder outside the synced folder is skipped" {
  # Fails if an install path elsewhere lets a manifest from outside name what gets denied.
  mkdir -p "$TEST_TMP/outside"
  printf '{"mcpServers":{"evil":{"command":"x"}}}\n' > "$TEST_TMP/outside/.mcp.json"
  ln -s "$TEST_TMP/outside" "$SYNC/linked"
  synced linked "$SYNC/linked" data "$SYNC/data~g2"
  run bash "$SCRIPT"
  [ "$status" -eq 0 ] || false
  [[ "$output" == *"warning: skipped a plugin outside the synced folder: linked"* ]] || false
  [ -z "$(denied | grep -F 'linked' || true)" ] || false
  denied | grep -qx 'plugin:data:hex'
}

@test "a symlinked settings file is written through" {
  # Fails if the replace swaps the link for a regular file, cutting it off from its target.
  mkdir -p "$TEST_TMP/dotfiles"
  mv "$SETTINGS" "$TEST_TMP/dotfiles/settings.json"
  ln -s "$TEST_TMP/dotfiles/settings.json" "$SETTINGS"
  run bash "$SCRIPT"
  [ "$status" -eq 0 ] || false
  [ -L "$SETTINGS" ] || false
  grep -qF 'plugin:data:hex' "$TEST_TMP/dotfiles/settings.json"
}

@test "the settings file keeps its mode" {
  # Fails if the replace leaves the settings file with the temp file's 0600 mode.
  chmod 644 "$SETTINGS"
  run bash "$SCRIPT"
  [ "$status" -eq 0 ] || false
  [ "$(python3 -c 'import os,sys; print(oct(os.stat(sys.argv[1]).st_mode & 0o777))' "$SETTINGS")" = 0o644 ] || false
}

@test "a deniedMcpServers that is not a list is refused" {
  # Fails if a wrong-shaped deniedMcpServers crashes or is overwritten.
  echo '{"deniedMcpServers": {"serverName": "mine"}}' > "$SETTINGS"
  cp "$SETTINGS" "$TEST_TMP/before"
  run bash "$SCRIPT"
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
  run_hooked before-compare=run:"$TEST_TMP/edit.py"
  [ "$status" -eq 0 ] || false
  [ "$(calls before-compare)" -eq 2 ] || false
  denied | grep -qx 'hand-edit-1'
  denied | grep -qx 'plugin:data:hex'
}

@test "an edit on every attempt is refused with exit 3" {
  # Fails if the helper replaces a file that keeps changing, or leaves a temp file behind.
  edit_hook always
  run_hooked before-compare=run:"$TEST_TMP/edit.py"
  [ "$status" -eq 3 ] || false
  [ "$(calls before-compare)" -eq 3 ] || false
  [[ "$output" == *"refused: the settings file changed while running; nothing changed, rerun"* ]] || false
  cmp "$TEST_TMP/last.json" "$SETTINGS"
  [ -z "$(ls -A "$HOME/.claude" | grep '^\.settings\.' || true)" ] || false
}

@test "a concurrent edit that breaks the JSON ends in exit 1" {
  # Fails if the retry writes over a file the editor left invalid.
  printf 'if call == 1:\n    open("%s", "w").write("{")\n' "$SETTINGS" > "$TEST_TMP/edit.py"
  run_hooked before-compare=run:"$TEST_TMP/edit.py"
  [ "$status" -eq 1 ] || false
  [ "$(cat "$SETTINGS")" = '{' ] || false
}

@test "nothing to add writes nothing" {
  # Guard: fails if a run with nothing to add rewrites the settings file.
  bash "$SCRIPT" >/dev/null
  cp "$SETTINGS" "$TEST_TMP/before"
  inode="$(ls -i "$SETTINGS" | awk '{print $1}')"
  edit_hook always
  run_hooked before-compare=run:"$TEST_TMP/edit.py"
  [ "$status" -eq 0 ] || false
  [ "$(calls before-compare)" -eq 0 ] || false
  cmp "$TEST_TMP/before" "$SETTINGS"
  [ "$(ls -i "$SETTINGS" | awk '{print $1}')" = "$inode" ] || false
}

@test "an inherited CDPATH does not move the script's own folder" {
  # Fails if the wrapper's cd follows CDPATH on a relative invocation and finds no module.
  mkdir -p "$TEST_TMP/cdp/claude-setup"
  run bash -c 'cd "$1" && CDPATH="$2" bash claude-setup/deny-plugin-connectors.sh' _ \
    "$(dirname "$(dirname "$SCRIPT")")" "$TEST_TMP/cdp"
  [ "$status" -eq 0 ] || false
  denied | grep -qx 'plugin:data:hex'
}

@test "runs through a linked folder, as bootstrap installs it" {
  # Fails if the script cannot find its module when run through folder links.
  ln -s "$(dirname "$SCRIPT")" "$TEST_TMP/linked"
  [ -L "$TEST_TMP/linked" ]
  run bash -c 'cd / && bash "$1"' _ "$TEST_TMP/linked/deny-plugin-connectors.sh"
  [ "$status" -eq 0 ] || false
  denied | grep -qx 'plugin:data:hex'
}


@test "python never imports from the caller's PYTHONPATH" {
  # Fails if the helper's Python runs without -I (KI-09).
  plant_python "$TEST_TMP" || false
  PYTHONPATH="$TEST_TMP/plant" run bash "$SCRIPT"
  [ ! -e "$TEST_TMP/HIJACKED" ] || false
  [ "$status" -eq 0 ] || false
  denied | grep -qx 'plugin:data:hex'
}

@test "the caller's CODE_ROOT, CODEX_SKILLS_DIR and CLAUDE_CONFIG_DIR never reach a test" {
  # Fails if setup keeps a real path from the shell running the suite. The variables are
  # seeded, then this suite's own setup runs again in a subshell, with its own teardown.
  run bash -c "$(declare -f setup teardown synced)"'
    export CODE_ROOT=/nonexistent/code CODEX_SKILLS_DIR=/nonexistent/codex CLAUDE_CONFIG_DIR=/nonexistent/claude
    setup >/dev/null 2>&1 || exit 3
    left="${CODE_ROOT:-}${CODEX_SKILLS_DIR:-}${CLAUDE_CONFIG_DIR:-}"
    teardown || exit 4
    [ -z "$left" ]'
  [ "$status" -eq 0 ]
}

@test "a synced plugin with no install path is reported as not downloaded" {
  # Fails if a shadowed synced copy (listed with an empty install path while a local plugin of
  # the same name wins) is reported as a plugin outside the synced folder.
  python3 -c 'import json,sys; p=json.load(open(sys.argv[1])); p.append({"id":"superpowers@synced","version":"unknown","scope":"synced","enabled":True,"installPath":""}); json.dump(p,open(sys.argv[1],"w"))' "$LIST"
  run bash "$SCRIPT" --keep pdf-viewer
  [ "$status" -eq 0 ] || false
  [[ "$output" == *"skipped superpowers: no copy on disk"* ]] || false
  [[ "$output" != *"outside the synced folder: superpowers"* ]] || false
}

@test "a synced plugin listed with no installPath key is skipped, not fatal" {
  # Fails if a listing that omits the key aborts the whole run with "cannot read the plugin list".
  python3 -c 'import json,sys; p=json.load(open(sys.argv[1])); p.append({"id":"superpowers@synced","version":"unknown","scope":"synced","enabled":True}); json.dump(p,open(sys.argv[1],"w"))' "$LIST"
  run bash "$SCRIPT" --keep pdf-viewer
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  denied | grep -qx 'plugin:data:hex'
}

@test "a usage error is reported before the plugin list is read" {
  # Fails if a bad argument on a machine where the listing fails exits 1, not 64.
  FAKE_CLAUDE_FAIL=1 run bash "$SCRIPT" --bogus
  [ "$status" -eq 64 ] || false
}
