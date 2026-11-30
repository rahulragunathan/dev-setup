#!/usr/bin/env bats
# Every run uses a fake HOME, a fake Code tree and a PATH holding only fakes plus the system
# directories, so nothing here reads or writes the real machine.

setup() {
  # A real path from the caller's shell must never reach a fixture (KI-01).
  unset CODE_ROOT CODEX_SKILLS_DIR CLAUDE_CONFIG_DIR GIT_CONFIG_PARAMETERS GIT_CONFIG_COUNT
  # bootstrap writes global git config: keep it inside the fake home.
  export XDG_CONFIG_HOME GIT_CONFIG_GLOBAL GIT_CONFIG_NOSYSTEM=1
  T="$(mktemp -d)"
  XDG_CONFIG_HOME="$T/home/.config" GIT_CONFIG_GLOBAL="$T/home/.gitconfig"
  CODE="$T/Code"
  mkdir -p "$CODE/dev-setup" "$CODE/Skills/alpha" "$CODE/Skills/beta" "$CODE/Skills/notes" "$T/home" "$T/bin"
  cp "$BATS_TEST_DIRNAME/../bootstrap.sh" "$BATS_TEST_DIRNAME/../install-link.sh" "$CODE/dev-setup/"
  cp "$BATS_TEST_DIRNAME/../markdownlint.jsonc" "$CODE/dev-setup/" 2>/dev/null || true
  echo "# alpha" > "$CODE/Skills/alpha/SKILL.md"
  echo "# beta" > "$CODE/Skills/beta/SKILL.md"
  echo "not a skill" > "$CODE/Skills/notes/README.md"
  # claude-setup lives in the hub; bootstrap links it into Skills.
  mkdir -p "$CODE/dev-setup/claude-setup"
  echo "# claude-setup" > "$CODE/dev-setup/claude-setup/SKILL.md"
  # brew records what it was asked to install; every tool starts present.
  printf '#!/bin/sh\necho "$*" >> "%s"\n' "$T/brew.log" > "$T/bin/brew"
  for tool in markdownlint-cli2 bats gh osv-scanner; do printf '#!/bin/sh\n' > "$T/bin/$tool"; done
  chmod +x "$T/bin/"*
  # Linked after the chmod, so the chmod never reaches the host's python3 through the link.
  ln -s "$(command -v python3)" "$T/bin/python3"
}
teardown() { rm -rf "$T"; }

boot() {
  HOME="$T/home" PATH="$T/bin:/usr/bin:/bin" run /bin/bash "$CODE/dev-setup/bootstrap.sh"
}
# git as the fake home sees it: never the runner's global or system config.
hgit() { HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" GIT_CONFIG_GLOBAL="$T/home/.gitconfig" GIT_CONFIG_NOSYSTEM=1 git "$@"; }

@test "links ~/.claude/skills to the Skills folder beside the hub" {
  boot
  [ "$status" -eq 0 ]
  [ -L "$T/home/.claude/skills" ]
  [ "$(cd "$T/home/.claude/skills" && pwd -P)" = "$(cd "$CODE/Skills" && pwd -P)" ]
}

@test "links each folder holding a SKILL.md into CODEX_SKILLS_DIR, and nothing else" {
  CODEX_SKILLS_DIR="$T/home/codex-skills" boot
  [ "$status" -eq 0 ]
  [ "$(cd "$T/home/codex-skills/alpha" && pwd -P)" = "$(cd "$CODE/Skills/alpha" && pwd -P)" ]
  [ "$(cd "$T/home/codex-skills/beta" && pwd -P)" = "$(cd "$CODE/Skills/beta" && pwd -P)" ]
  [ ! -e "$T/home/codex-skills/notes" ]
}

@test "without CODEX_SKILLS_DIR it says it skipped Codex and links nothing for it" {
  boot
  [ "$status" -eq 0 ]
  [[ "$output" == *"CODEX_SKILLS_DIR not set"* ]] || false
  [ -z "$(find "$T/home" -name alpha)" ]
}

@test "installs only the tools that are missing" {
  rm "$T/bin/markdownlint-cli2" "$T/bin/gh"
  boot
  [ "$status" -eq 0 ]
  [ "$(cat "$T/brew.log")" = "install markdownlint-cli2
install gh" ]
}

@test "installs osv-scanner when it is missing, and nothing when it is present" {
  # Fails if the dependency scan's scanner is not among the shared tools.
  rm "$T/bin/osv-scanner"
  boot
  [ "$status" -eq 0 ] || false
  [ "$(cat "$T/brew.log")" = "install osv-scanner" ] || false
  printf '#!/bin/sh\n' > "$T/bin/osv-scanner"; chmod +x "$T/bin/osv-scanner"; : > "$T/brew.log"
  boot
  [ "$status" -eq 0 ] || false
  [ ! -s "$T/brew.log" ] || false
  [[ "$output" != *"older than v2"* ]]
}

@test "an osv-scanner missing after install is not called old" {
  # Fails if a scanner not on PATH is reported as older than v2 (pass 2, Gemini c4 10).
  rm "$T/bin/osv-scanner"
  boot
  [ "$status" -eq 0 ] || false
  [[ "$output" != *"older than v2"* ]] || false
  [[ "$output" == *"osv-scanner is not on PATH"* ]]
}

@test "an osv-scanner older than v2 is named, with the upgrade command" {
  # Fails if a v1 scanner, which lacks `scan source`, passes setup silently (pass 1, Codex 27).
  printf '#!/bin/sh\n[ "$1" = scan ] && { echo "unknown command" >&2; exit 1; }\nexit 0\n' > "$T/bin/osv-scanner"
  chmod +x "$T/bin/osv-scanner"
  boot
  [ "$status" -eq 0 ] || false
  [[ "$output" == *"brew upgrade osv-scanner"* ]]
}

@test "a failed install stops the run with a non-zero status" {
  rm "$T/bin/gh"
  printf '#!/bin/sh\nexit 1\n' > "$T/bin/brew"
  boot
  [ "$status" -ne 0 ]
}

@test "writes the pinned markdownlint config only when none exists" {
  boot
  [ "$status" -eq 0 ]
  grep -q '"MD013": false' "$T/home/.markdownlint.jsonc"
  echo '{ "mine": true }' > "$T/home/.markdownlint.jsonc"
  boot
  [ "$status" -eq 0 ]
  [ "$(cat "$T/home/.markdownlint.jsonc")" = '{ "mine": true }' ]
}

@test "a second run consumes no backup" {
  CODEX_SKILLS_DIR="$T/home/codex-skills" boot
  CODEX_SKILLS_DIR="$T/home/codex-skills" boot
  [ "$status" -eq 0 ]
  [ ! -e "$T/home/.claude/skills.local.bak" ]
  [ ! -e "$T/home/codex-skills/alpha.local.bak" ]
}

@test "a missing Skills folder fails before linking anything" {
  rm -r "$CODE/Skills"
  boot
  [ "$status" -eq 1 ]
  [[ "$output" == *"NO SKILLS FOLDER"* ]] || false
  [ ! -e "$T/home/.claude/skills" ]
}

@test "links Skills/claude-setup to dev-setup/claude-setup" {
  # red if claude-setup is not reachable from Skills, so /claude-setup would not load
  boot
  [ "$status" -eq 0 ]
  [ -L "$CODE/Skills/claude-setup" ]
  [ "$(cd "$CODE/Skills/claude-setup" && pwd -P)" = "$(cd "$CODE/dev-setup/claude-setup" && pwd -P)" ]
}

@test "refuses while Skills/claude-setup is a real folder, and says to move it out" {
  # red if the old folder is moved to claude-setup.local.bak, which would load as a second skill
  mkdir "$CODE/Skills/claude-setup"
  echo "# old claude-setup" > "$CODE/Skills/claude-setup/SKILL.md"
  boot
  [ "$status" -ne 0 ]
  # Red if it still sends the retired repo to Skills/Archive, which no longer exists.
  [[ "$output" == *"OUT OF Skills"* ]] || false
  [ "$(cat "$CODE/Skills/claude-setup/SKILL.md")" = "# old claude-setup" ]
  [ ! -e "$CODE/Skills/claude-setup.local.bak" ]
}

@test "links claude-setup into CODEX_SKILLS_DIR too" {
  # red if Codex never gets claude-setup, which is linked into Skills rather than living there
  CODEX_SKILLS_DIR="$T/home/codex-skills" boot
  [ "$status" -eq 0 ]
  [ "$(cd "$T/home/codex-skills/claude-setup" && pwd -P)" = "$(cd "$CODE/dev-setup/claude-setup" && pwd -P)" ]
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

NOREPLY=13843999+rahulragunathan@users.noreply.github.com
# email_in <origin> [second remote]: the email a fresh repository with those remotes commits with.
email_in() {
  local r; r="$(mktemp -d "$T/repo.XXXXXX")"; hgit init -q "$r"; hgit -C "$r" remote add origin "$1"
  [ -z "${2:-}" ] || hgit -C "$r" remote add second "$2"
  hgit -C "$r" config user.email || true
}

@test "a repository with a remote on the GitHub account commits with the noreply email, others keep the global one" {
  # Fails if any remote form on the account (ssh, ssh://, https, https with a user) keeps the
  # private global email, which GitHub's email privacy rejects on push, or if a remote elsewhere,
  # or another owner on GitHub, is switched too.
  hgit config --global user.email private@example.test
  boot
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  for url in git@github.com:rahulragunathan/x.git ssh://git@github.com/rahulragunathan/x.git \
             https://github.com/rahulragunathan/x https://rahulragunathan@github.com/rahulragunathan/x.git; do
    [ "$(email_in "$url")" = "$NOREPLY" ] || { echo "$url: $(email_in "$url")"; false; }
  done
  for url in git@example.com:other/x.git git@github.com:someone-else/x.git; do
    [ "$(email_in "$url")" = private@example.test ] || { echo "$url: $(email_in "$url")"; false; }
  done
}

@test "the rule outlasts a global email set after bootstrap, and a rerun adds nothing" {
  # Fails if a [user] section written below the include overrides it, or a rerun duplicates the
  # include, fails, or leaves the include above that section.
  boot
  [ "$status" -eq 0 ] || false
  hgit config --global user.email private@example.test
  boot
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(email_in git@github.com:rahulragunathan/x.git)" = "$NOREPLY" ] || false
  for url in 'git@github.com:rahulragunathan/**' 'ssh://git@github.com/rahulragunathan/**' \
             'https://github.com/rahulragunathan/**' 'https://*@github.com/rahulragunathan/**'; do
    [ "$(hgit config --global --get-all "includeIf.hasconfig:remote.*.url:$url.path" | wc -l | tr -d ' ')" = 1 ] || { echo "$url"; false; }
  done
}

@test "bootstrap keeps another include for the same remotes, and refuses a settings file it did not write" {
  # Fails if bootstrap replaces the user's own include for the account's remotes, or registers
  # an existing ~/.gitconfig-github-noreply that holds more than the email (a hooksPath, say).
  printf '[commit]\n\tgpgsign = true\n' > "$T/home/.mine.gitconfig"
  hgit config --global 'includeIf.hasconfig:remote.*.url:git@github.com:rahulragunathan/**.path' "$T/home/.mine.gitconfig"
  boot
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  r="$(mktemp -d "$T/repo.XXXXXX")"; hgit init -q "$r"; hgit -C "$r" remote add origin git@github.com:rahulragunathan/x.git
  [ "$(hgit -C "$r" config commit.gpgsign)" = true ] || false
  printf '[user]\n\temail = %s\n[core]\n\thooksPath = /tmp/evil\n' "$NOREPLY" > "$T/home/.gitconfig-github-noreply"
  boot
  [ "$status" -ne 0 ] || false
  [[ "$output" == *"gitconfig-github-noreply"* ]] || false
}
