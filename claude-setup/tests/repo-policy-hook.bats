#!/usr/bin/env bats
#
# repo-policy-hook.sh, the SessionStart hook step 2 of SKILL.md installs. It runs from a copy of
# the repo's layout, with a stub repo-policies.sh that records each call and a fake gh that only
# names the signed-in user. Each test names what turns it red.

setup() {
  export TEST_TMP="$(mktemp -d)"
  export HOME="$TEST_TMP/home" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  local here; here="$(cd "$(dirname "$BATS_TEST_FILENAME")" && pwd)"
  SKILL_DIR="$(dirname "$here")"
  mkdir -p "$HOME" "$TEST_TMP/dev-setup/claude-setup" "$TEST_TMP/bin" "$TEST_TMP/repo"
  cp "$SKILL_DIR/repo-policy-hook.sh" "$TEST_TMP/dev-setup/claude-setup/"
  # Reached as on a real Mac: ~/.claude/skills and the skill inside it are both links.
  mkdir -p "$HOME/.claude" "$TEST_TMP/Skills"
  ln -s "$TEST_TMP/Skills" "$HOME/.claude/skills"
  ln -s "$TEST_TMP/dev-setup/claude-setup" "$TEST_TMP/Skills/claude-setup"
  HOOK="$HOME/.claude/skills/claude-setup/repo-policy-hook.sh"
  export CALLS="$TEST_TMP/calls" RESULT=0
  : > "$CALLS"
  cat > "$TEST_TMP/dev-setup/repo-policies.sh" <<'S'
#!/bin/bash
echo "$*" >> "$CALLS"
[ "$RESULT" != 1 ] || printf '%s differs from the policies:\n- main is not protected\n' "$2"
exit "$RESULT"
S
  printf '#!/bin/sh\n[ "$*" = "config get -h github.com user" ] && echo me\n' > "$TEST_TMP/bin/gh"
  chmod +x "$TEST_TMP/bin/gh"
  export PATH="$TEST_TMP/bin:$PATH"
  cd "$TEST_TMP/repo"
  git init -q .
  git remote add origin git@github.com:me/r.git
}

teardown() { cd /; [ -n "${TEST_TMP:-}" ] && rm -rf "$TEST_TMP"; }

@test "a difference reaches Claude, with the command that fixes it" {
  # Fails if the output is not the JSON Claude Code reads, or leaves out the repo, the difference,
  # the command, or the instruction to ask first, or if the links hide repo-policies.sh.
  RESULT=1 run bash "$HOOK"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  text="$(jq -er 'select(.hookSpecificOutput.hookEventName == "SessionStart") | .hookSpecificOutput.additionalContext' <<< "$output")"
  [[ "$text" == *"me/r differs"* && "$text" == *"- main is not protected"* ]] || { echo "$text"; false; }
  [[ "$text" == *"dev-setup/repo-policies.sh\" me/r"* && "$text" == *"until the user agrees"* ]] || { echo "$text"; false; }
}

@test "a repo with a difference is checked again next session" {
  # Fails if a difference counts as checked, so an unread message silences the repo for a week.
  RESULT=1 bash "$HOOK"; RESULT=1 bash "$HOOK"
  [ "$(grep -c . "$CALLS")" -eq 2 ] || { cat "$CALLS"; false; }
}

@test "a repo that follows the policies is silent, and is checked once a week" {
  # Fails if a match prints anything, is checked every session, or is never checked again.
  run bash "$HOOK"
  [ "$status" -eq 0 ] && [ -z "$output" ] || { echo "$output"; false; }
  bash "$HOOK"
  [ "$(cat "$CALLS")" = "--check me/r" ] || { cat "$CALLS"; false; }
  find "$HOME" -type f -exec touch -t "$(date -v-8d +%Y%m%d%H%M)" {} +
  bash "$HOOK"
  [ "$(grep -c . "$CALLS")" -eq 2 ] || { cat "$CALLS"; false; }
}

@test "when GitHub cannot be read it says nothing and tries again next session" {
  # Fails if being offline shows up as a message, an error, or a completed check.
  RESULT=2 run bash "$HOOK"
  [ "$status" -eq 0 ] && [ -z "$output" ] || { echo "$output"; false; }
  RESULT=2 bash "$HOOK"
  [ "$(grep -c . "$CALLS")" -eq 2 ] || false
}

@test "only the user's own GitHub repos are checked, over ssh or https" {
  # Fails if another owner's repo, another host, a repo with no remote or a plain folder is
  # checked, or if either form of the user's own remote is missed.
  for url in git@github.com:other/r.git https://example.com/me/r.git; do
    git remote set-url origin "$url"; run bash "$HOOK"
    [ "$status" -eq 0 ] && [ -z "$output" ] || { echo "$url: $output"; false; }
  done
  git remote remove origin; run bash "$HOOK"; [ "$status" -eq 0 ] || false
  cd "$TEST_TMP"; run bash "$HOOK"; [ "$status" -eq 0 ] || false
  [ ! -s "$CALLS" ] || { cat "$CALLS"; false; }
  cd "$TEST_TMP/repo"; git remote add origin https://github.com/me/other.name
  bash "$HOOK"
  [ "$(cat "$CALLS")" = "--check me/other.name" ] || { cat "$CALLS"; false; }
}

@test "SKILL.md installs this hook in the background" {
  # Fails if the settings block is not valid JSON, names a missing script, or would hold up the
  # start of a session.
  block="$(awk '/^ *```json$/ {b=""; on=1; next} on && /^ *```/ {on=0; if (b ~ /SessionStart/) print b} on {b = b $0 "\n"}' "$SKILL_DIR/SKILL.md")"
  jq -e '.hooks.SessionStart[0].hooks[0].async == true' <<< "$block" || { echo "$block"; false; }
  [[ "$(jq -r '.hooks.SessionStart[0].hooks[0].command' <<< "$block")" == *'/.claude/skills/claude-setup/repo-policy-hook.sh"' ]] || false
}
