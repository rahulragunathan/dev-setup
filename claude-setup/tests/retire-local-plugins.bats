#!/usr/bin/env bats
#
# retire-local-plugins.sh moves a machine from local plugin installs to the claude.ai account's
# synced ones. `claude` is faked: it prints $LIST and $MLIST for the two listings and records
# every other call. Every run uses a fake HOME. Each test names what turns it red.

load ../../tests/helpers/plant-python

setup() {
  unset CODE_ROOT CODEX_SKILLS_DIR CLAUDE_CONFIG_DIR
  export TEST_TMP="$(mktemp -d)"
  export HOME="$TEST_TMP/home"
  local here; here="$(cd "$(dirname "$BATS_TEST_FILENAME")" && pwd)"
  export SCRIPT="$(dirname "$here")/retire-local-plugins.sh"
  export LIST="$TEST_TMP/list.json" MLIST="$TEST_TMP/mlist.json" CALLS="$TEST_TMP/calls"
  mkdir -p "$TEST_TMP/bin" "$HOME/.claude" "$TEST_TMP/Code/Plugins/dev-skills"
  printf '%s\n' '#!/bin/sh' \
    'case "$*" in' \
    '  "plugin list --json") cat "$LIST" ;;' \
    '  "plugin marketplace list --json") cat "$MLIST" ;;' \
    '  *) echo "$*" >> "$CALLS"; [ -z "${FAKE_FAIL:-}" ] || exit 1 ;;' \
    'esac' > "$TEST_TMP/bin/claude"
  chmod +x "$TEST_TMP/bin/claude"
  export PATH="$TEST_TMP/bin:$PATH"
  ln -s "$TEST_TMP/Code/Plugins/dev-skills" "$HOME/.claude/dev-skills"
  # Synced copies on disk, one folder per plugin under an account folder, as Claude Code lays them out.
  SYNC="$HOME/.claude/plugins/synced/acct"
  synced_copy dev-skills 2.3.1 https://github.com/rahulragunathan/dev-skills
  synced_copy drawio 2.0.0 https://github.com/rahulragunathan/drawio
  synced_copy superpowers 7.0.2 https://github.com/obra/superpowers
  mkdir -p "$TEST_TMP/cache/superpowers/.claude-plugin"
  printf '{"name":"superpowers","version":"7.0.2","repository":"https://github.com/obra/superpowers"}\n' \
    > "$TEST_TMP/cache/superpowers/.claude-plugin/plugin.json"
  legacy
}

teardown() { [ -n "${TEST_TMP:-}" ] && rm -rf "$TEST_TMP"; }

synced_copy() {
  mkdir -p "$SYNC/$1-folder/.claude-plugin"
  printf '{"name":"%s","version":"%s","repository":"%s"}\n' "$1" "$2" "$3" > "$SYNC/$1-folder/.claude-plugin/plugin.json"
}

# legacy: the lists of a machine still on local installs. Shadowed synced copies show as the
# real CLI shows them: version unknown, no install path.
legacy() {
  python3 -c '
import json, sys
home, tmp = sys.argv[1], sys.argv[2]
def item(i, scope, enabled, path=""):
    return {"id": i, "version": "1.0.0" if path else "unknown", "scope": scope, "enabled": enabled, "installPath": path}
plugins = [item("dev-skills@dev-skills", "user", True, home + "/.claude/dev-skills"),
           item("superpowers@claude-plugins-official", "user", True, tmp + "/cache/superpowers"),
           item("firebase@claude-plugins-official", "user", False, "/c/firebase"),
           item("github@claude-plugins-official", "user", False, "/c/github"),
           item("dev-skills@synced", "synced", True), item("drawio@synced", "synced", True),
           item("superpowers@synced", "synced", True),
           item("data@synced", "synced", True, home + "/.claude/plugins/synced/acct/data")]
json.dump(plugins, open(sys.argv[3], "w"))
json.dump([{"name": "claude-plugins-official", "source": "github", "repo": "anthropics/claude-plugins-official"},
           {"name": "dev-skills", "source": "directory", "path": home + "/.claude/dev-skills"}], open(sys.argv[4], "w"))
' "$HOME" "$TEST_TMP" "$LIST" "$MLIST"
}

# edit_list PYTHON: change the parsed plugin list `p` and marketplace list `m` in place.
edit_list() {
  python3 -c '
import json, sys
p = json.load(open(sys.argv[1])); m = json.load(open(sys.argv[2]))
exec(sys.argv[3])
json.dump(p, open(sys.argv[1], "w")); json.dump(m, open(sys.argv[2], "w"))' "$LIST" "$MLIST" "$1"
}

calls() { [ -f "$CALLS" ] && cat "$CALLS" || true; }

@test "a legacy machine is migrated: directory marketplace, link and disabled plugins go" {
  # Fails if any legacy registration survives, or something else is removed.
  run bash "$SCRIPT"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$(calls)" == *"plugin marketplace remove dev-skills --scope user"* ]] || false
  [[ "$(calls)" == *"plugin uninstall firebase@claude-plugins-official --scope user"* ]] || false
  [[ "$(calls)" == *"plugin uninstall github@claude-plugins-official --scope user"* ]] || false
  [[ "$(calls)" == *"plugin uninstall superpowers@claude-plugins-official --scope user"* ]] || false
  [ "$(calls | wc -l | tr -d ' ')" -eq 4 ] || false
  [ ! -e "$HOME/.claude/dev-skills" ] && [ ! -L "$HOME/.claude/dev-skills" ] || false
  [ -d "$TEST_TMP/Code/Plugins/dev-skills" ] || false
}

@test "a synced copy that has not arrived stops everything" {
  # Fails if the local install is removed before the account's copy is on this machine.
  edit_list 'p[:] = [x for x in p if x["id"] != "drawio@synced"]'
  run bash "$SCRIPT"
  [ "$status" -eq 1 ] || false
  [[ "$output" == *"drawio"* ]] || false
  [ -z "$(calls)" ] || false
  [ -L "$HOME/.claude/dev-skills" ] || false
}

@test "a listed synced copy with no folder on disk stops everything" {
  # Fails if a listing alone is taken as proof the plugin was downloaded.
  rm -r "$SYNC/drawio-folder"
  run bash "$SCRIPT"
  [ "$status" -eq 1 ] || false
  [[ "$output" == *"drawio from your claude.ai account is not on this machine yet"* ]] || false
  [[ "$output" != *Traceback* ]] || false
  [ -z "$(calls)" ] || false
}

@test "superpowers from another repository stops everything" {
  # Fails if the reviewed official copy is replaced by a same-named plugin from elsewhere.
  synced_copy superpowers 9.9.9 https://github.com/someone-else/superpowers
  run bash "$SCRIPT"
  [ "$status" -eq 1 ] || false
  [[ "$output" == *"superpowers"* ]] || false
  [ -z "$(calls)" ] || false
}

@test "only the registration setup made is removed" {
  # Fails if a same-named marketplace at another path, or a link pointing elsewhere, is removed.
  edit_list 'm[1]["path"] = "/elsewhere/dev-skills"'
  rm "$HOME/.claude/dev-skills"; mkdir -p "$TEST_TMP/other"; ln -s "$TEST_TMP/other" "$HOME/.claude/dev-skills"
  run bash "$SCRIPT"
  [ "$status" -eq 0 ] || false
  [[ "$(calls)" != *"marketplace remove"* ]] || false
  [ -L "$HOME/.claude/dev-skills" ] || false
}

@test "an enabled or project-scope plugin is kept and reported" {
  # Fails if a plugin someone switched on, or one another project installed, is uninstalled.
  edit_list 'p[2]["enabled"] = True; p[3]["scope"] = "project"'
  run bash "$SCRIPT"
  [ "$status" -eq 0 ] || false
  [[ "$(calls)" != *"firebase"* && "$(calls)" != *"github@"* ]] || false
  [[ "$output" == *"kept: firebase@claude-plugins-official is enabled"* ]] || false
}

@test "a migrated or fresh machine sees nothing but the listings" {
  # Fails if a rerun on a migrated machine calls anything that changes state.
  edit_list 'p[:] = [x for x in p if x["scope"] == "synced"]; m[:] = m[:1]'
  rm "$HOME/.claude/dev-skills"
  run bash "$SCRIPT"
  [ "$status" -eq 0 ] || false
  [ -z "$(calls)" ] || false
}

@test "malformed listings change nothing" {
  # Fails if unreadable CLI output is taken as an empty machine and the run carries on.
  printf 'not json' > "$LIST"
  run bash "$SCRIPT"
  [ "$status" -eq 1 ] || false
  [ -z "$(calls)" ] || false
  [ -L "$HOME/.claude/dev-skills" ] || false
}

@test "--dry-run prints the plan and changes nothing" {
  # Fails if a dry run calls the CLI or removes the link.
  run bash "$SCRIPT" --dry-run
  [ "$status" -eq 0 ] || false
  [[ "$output" == *"would run: claude plugin marketplace remove dev-skills --scope user"* ]] || false
  [ -z "$(calls)" ] || false
  [ -L "$HOME/.claude/dev-skills" ] || false
}

@test "a legacy localclaude registration is retired" {
  # Fails if an older machine keeps localclaude, whose skills would load twice.
  edit_list 'p.append({"id": "localclaude@localclaude-marketplace", "version": "1", "scope": "user", "enabled": True, "installPath": "/x"}); m.append({"name": "localclaude-marketplace", "source": "directory", "path": "/x"})'
  mkdir -p "$TEST_TMP/lc"; ln -s "$TEST_TMP/lc" "$HOME/.claude/localclaude-plugins"
  run bash "$SCRIPT"
  [ "$status" -eq 0 ] || false
  [[ "$(calls)" == *"plugin uninstall localclaude@localclaude-marketplace --scope user"* ]] || false
  [[ "$(calls)" == *"plugin marketplace remove localclaude-marketplace --scope user"* ]] || false
  [ ! -L "$HOME/.claude/localclaude-plugins" ] || false
}

@test "a failed CLI call stops the run before the link goes" {
  # Fails if the link is removed after the marketplace removal failed.
  FAKE_FAIL=1 run bash "$SCRIPT"
  [ "$status" -eq 1 ] || false
  [ -L "$HOME/.claude/dev-skills" ] || false
}

@test "python never imports from the caller's PYTHONPATH" {
  # Fails if the script's Python runs without -I (KI-09).
  plant_python "$TEST_TMP" || false
  PYTHONPATH="$TEST_TMP/plant" run bash "$SCRIPT" --dry-run
  [ ! -e "$TEST_TMP/HIJACKED" ] || false
  [ "$status" -eq 0 ] || false
}

@test "two copies of one account plugin on disk stop the run" {
  # Fails if a stale revision folder can stand in for the current copy in the checks.
  mkdir -p "$SYNC/superpowers~old/.claude-plugin"
  printf '{"name":"superpowers","version":"1.0.0","repository":"https://github.com/someone-else/superpowers"}\n' > "$SYNC/superpowers~old/.claude-plugin/plugin.json"
  run bash "$SCRIPT"
  [ "$status" -eq 1 ] || false
  [[ "$output" == *"more than one copy of superpowers"* ]] || false
  [ -z "$(calls)" ] || false
}

@test "a dry run says it changed nothing" {
  # Fails if a dry run's last line reports plugins as retired.
  run bash "$SCRIPT" --dry-run
  [ "$status" -eq 0 ] || false
  [[ "${lines[${#lines[@]}-1]}" == "ok: dry run, nothing changed" ]] || false
}

@test "no claude on PATH is a clean refusal" {
  # Fails if a missing CLI ends in a Python traceback instead of exit 1 with a message.
  PATH="/usr/bin:/bin" run /bin/bash "$SCRIPT"
  [ "$status" -eq 1 ] || false
  [[ "$output" == *"claude is not on PATH"* && "$output" != *Traceback* ]] || false
}

# A second, newer dev-skills folder beside the first, as the sync leaves after a release.
newer_dev_skills() {
  mkdir -p "$SYNC/dev-skills-g3-folder/.claude-plugin"
  printf '{"name":"dev-skills","version":"2.4.1","repository":"https://github.com/rahulragunathan/dev-skills"}\n' \
    > "$SYNC/dev-skills-g3-folder/.claude-plugin/plugin.json"
}

@test "an older copy the sync marks stale is ignored" {
  # Fails if a folder the account sync lists in staleDirs counts as a second copy (KI-25).
  newer_dev_skills
  printf '{"plugins":[],"staleDirs":["dev-skills-folder"]}\n' > "$SYNC/manifest.json"
  run bash "$SCRIPT" --dry-run
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *"account copy: dev-skills 2.4.1"* ]] || false
}

@test "the install path the CLI lists picks the copy in use" {
  # Fails if the folder search overrides the copy `claude plugin list` names (KI-25).
  newer_dev_skills
  edit_list 'next(x for x in p if x["id"] == "dev-skills@synced")["installPath"] = "'"$SYNC"'/dev-skills-g3-folder"'
  run bash "$SCRIPT" --dry-run
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *"account copy: dev-skills 2.4.1"* ]] || false
}

@test "the retirement summary names each call without a dangling scope flag" {
  # Fails if the summary cuts each call off after `--scope`.
  run bash "$SCRIPT"
  [ "$status" -eq 0 ] || false
  [[ "${lines[${#lines[@]}-1]}" == "ok: retired "* ]] || false
  [[ "${lines[${#lines[@]}-1]}" != *"--scope"* ]] || false
  [[ "${lines[${#lines[@]}-1]}" == *"uninstall firebase@claude-plugins-official"* ]] || false
}
