#!/usr/bin/env bats
#
# deny-plugin-connectors.sh writes the claude.ai-synced plugins' connectors into
# deniedMcpServers. Every run uses a fake HOME. Each test names what turns it red.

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

@test "the caller's CODE_ROOT, CODEX_SKILLS_DIR and CLAUDE_CONFIG_DIR never reach a test" {
  # Fails if setup keeps a real path from the shell running the suite. The variables are
  # seeded here, then setup runs again, so the test does not rely on a clean caller.
  run bash -c '
    export CODE_ROOT=/nonexistent/code CODEX_SKILLS_DIR=/nonexistent/codex CLAUDE_CONFIG_DIR=/nonexistent/claude
    load() { :; }
    source "$1"
    setup >/dev/null 2>&1 || exit 3
    left="${CODE_ROOT:-}${CODEX_SKILLS_DIR:-}${CLAUDE_CONFIG_DIR:-}"
    teardown >/dev/null 2>&1 || true
    [ -z "$left" ]' _ "$BATS_TEST_FILENAME"
  [ "$status" -eq 0 ]
}
