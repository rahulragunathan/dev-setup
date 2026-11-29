#!/usr/bin/env bats
#
# set-auto-updates.sh sets "autoUpdates": true in ~/.claude.json, a file that holds account
# tokens, so it must never print the file and must keep every other key. Every run uses a fake
# HOME with a made-up token. Each test names what turns it red (KI-26).

setup() {
  unset CLAUDE_CONFIG_DIR
  export TEST_TMP="$(mktemp -d)"
  export HOME="$TEST_TMP/home"
  mkdir -p "$HOME"
  export CJ="$HOME/.claude.json"
  local here; here="$(cd "$(dirname "$BATS_TEST_FILENAME")" && pwd)"
  export SCRIPT="$(dirname "$here")/set-auto-updates.sh"
  printf '{"oauthAccount":{"token":"FAKE-TOKEN-1234"},"autoUpdates":false,"projects":{"/x":{"a":1}}}\n' > "$CJ"
  chmod 600 "$CJ"
}

teardown() { [ -n "${TEST_TMP:-}" ] && rm -rf "$TEST_TMP"; }

value() { python3 -I -c 'import json,sys; print(json.dumps(json.load(open(sys.argv[1])).get(sys.argv[2])))' "$CJ" "$1"; }

@test "sets autoUpdates true and keeps every other key" {
  # Fails if the helper is missing, leaves autoUpdates false, or drops another key.
  run bash "$SCRIPT"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(value autoUpdates)" = true ]
  [ "$(value projects)" = '{"/x": {"a": 1}}' ]
  [ "$(value oauthAccount)" = '{"token": "FAKE-TOKEN-1234"}' ]
}

@test "never prints the file" {
  # Fails if any of the file's content, such as a token, reaches the output.
  run bash "$SCRIPT"
  [[ "$output" != *FAKE-TOKEN* ]] || false
  [[ "$output" == "ok: autoUpdates is on" ]] || false
}

@test "keeps the file private" {
  # Fails if the rewrite leaves ~/.claude.json readable by others.
  run bash "$SCRIPT"
  [ "$(stat -f %Lp "$CJ")" = 600 ]
}

@test "a file that is not a JSON object is left alone" {
  # Fails if unreadable JSON is replaced, which would lose the account's state.
  printf 'not json FAKE-TOKEN-1234\n' > "$CJ"
  cp "$CJ" "$TEST_TMP/before"
  run bash "$SCRIPT"
  [ "$status" -eq 1 ]
  cmp "$CJ" "$TEST_TMP/before"
  [[ "$output" != *FAKE-TOKEN* ]] || false
}

@test "already on is reported and the file is not rewritten" {
  # Fails if a file that needs no change is rewritten anyway.
  printf '{"autoUpdates":true,"k":1}\n' > "$CJ"
  touch -t 202001010000.00 "$CJ"
  before="$(stat -f %m "$CJ")"
  run bash "$SCRIPT"
  [ "$status" -eq 0 ]
  [[ "$output" == "ok: autoUpdates was already on" ]] || false
  [ "$(stat -f %m "$CJ")" = "$before" ]
}

@test "no file yet: nothing to set" {
  # Fails if the helper creates ~/.claude.json, which Claude Code itself owns.
  rm "$CJ"
  run bash "$SCRIPT"
  [ "$status" -eq 2 ]
  [ ! -e "$CJ" ]
}
