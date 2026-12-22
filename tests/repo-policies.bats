#!/usr/bin/env bats
#
# repo-policies.sh, run with a fake gh that records each write and answers reads from the
# environment. Each test names what turns it red.

setup() {
  export TEST_TMP="$(mktemp -d)"
  local here; here="$(cd "$(dirname "$BATS_TEST_FILENAME")" && pwd)"
  SCRIPT="$(dirname "$here")/repo-policies.sh"
  mkdir -p "$TEST_TMP/bin"
  export WRITES="$TEST_TMP/writes" FAKE_VISIBILITY=public FAKE_BRANCH=yes
  export FAKE_PROTECTION='{"message":"Branch not protected","status":"404"}' FAKE_PROTECTION_EXIT=1
  export FAKE_ALERTS=on FAKE_SETTINGS='{"archived":false}'
  : > "$WRITES"
  # Reads apply --jq with the real jq, as gh does on success; an error prints the raw body.
  cat > "$TEST_TMP/bin/gh" <<'S'
#!/bin/bash
[ "$1" = api ] || exit 9
shift; method=GET path="" filter=. input="" fields=""
while [ $# -gt 0 ]; do
  case "$1" in
    -X) method="$2"; shift ;; --jq) filter="$2"; shift ;; --input) input="$(cat)"; shift ;;
    -F) fields="$fields $2"; shift ;; --silent) ;; *) path="$1" ;;
  esac
  shift
done
if [ "$method" != GET ]; then echo "$method $path$fields $(printf '%s' "$input" | jq -c . 2>/dev/null)" >> "$WRITES"; exit 0; fi
case "$path" in
  repos/me/r) jq -n --arg v "$FAKE_VISIBILITY" --argjson s "$FAKE_SETTINGS" '{visibility: $v, default_branch: "main",
      allow_squash_merge: true, allow_merge_commit: false, allow_rebase_merge: false, delete_branch_on_merge: true}
    + (if $v == "public" then {security_and_analysis: {secret_scanning: {status: "enabled"},
      secret_scanning_push_protection: {status: "enabled"}}} else {} end) * $s' | jq -r "$filter" ;;
  repos/me/r/vulnerability-alerts)
    case "$FAKE_ALERTS" in on) ;; off) echo '{"message":"Vulnerability alerts are disabled.","status":"404"}'; exit 1 ;;
      *) echo '{"message":"Server Error","status":"500"}'; exit 1 ;; esac ;;
  repos/me/r/automated-security-fixes) jq -r "$filter" <<< "{\"enabled\":${FAKE_FIXES:-true}}" ;;
  repos/me/r/private-vulnerability-reporting)
    [ "$FAKE_VISIBILITY" = public ] || exit 9
    jq -r "$filter" <<< "{\"enabled\":${FAKE_REPORTING:-true}}" ;;
  repos/me/r/branches/main) [ "$FAKE_BRANCH" = yes ] || { echo '{"message":"Branch not found"}'; exit 1; } ;;
  repos/me/r/branches/main/protection)
    [ "$FAKE_PROTECTION_EXIT" = 0 ] || { echo "$FAKE_PROTECTION"; exit "$FAKE_PROTECTION_EXIT"; }
    jq -r "$filter" <<< "$FAKE_PROTECTION" ;;
  *) exit 9 ;;
esac
S
  chmod +x "$TEST_TMP/bin/gh"
  export PATH="$TEST_TMP/bin:$PATH"
}

teardown() { [ -n "${TEST_TMP:-}" ] && rm -rf "$TEST_TMP"; }

protection_sent() { sed -n 's/^PUT repos\/me\/r\/branches\/main\/protection //p' "$WRITES"; }

@test "a public repo gets every policy" {
  # Fails if a merge method, branch deletion, a protection rule or a security feature is missed.
  run bash "$SCRIPT" me/r
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  for f in '"allow_squash_merge":true' '"allow_merge_commit":false' '"allow_rebase_merge":false' '"delete_branch_on_merge":true'; do
    grep -q "^PATCH repos/me/r .*$f" "$WRITES" || { echo "missing $f"; false; }
  done
  protection_sent | jq -e '.required_pull_request_reviews.required_approving_review_count == 0
    and .enforce_admins and .required_linear_history and .required_conversation_resolution
    and .allow_force_pushes == false and .allow_deletions == false
    and .required_status_checks == null and has("restrictions")' || { cat "$WRITES"; false; }
  grep -q '^PUT repos/me/r/vulnerability-alerts' "$WRITES"
  grep -q '^PUT repos/me/r/automated-security-fixes' "$WRITES"
  grep -q '^PUT repos/me/r/private-vulnerability-reporting' "$WRITES"
  grep '"secret_scanning":{"status":"enabled"}' "$WRITES" | grep -q '"secret_scanning_push_protection":{"status":"enabled"}'
}

@test "a private repo skips what GitHub offers only on public ones" {
  # Fails if the script asks for secret scanning on a private repo, where GitHub refuses it.
  FAKE_VISIBILITY=private run bash "$SCRIPT" me/r
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ -n "$(protection_sent)" ] || false
  ! grep -qE 'secret_scanning|private-vulnerability' "$WRITES" || false
}

@test "a rerun keeps the checks a repo already requires" {
  # Fails if replacing the protection drops the required CI checks or their strictness.
  export FAKE_PROTECTION_EXIT=0
  export FAKE_PROTECTION='{"required_status_checks":{"strict":true,"contexts":["test","lint"],"checks":[{"context":"test","app_id":15368},{"context":"lint","app_id":null}]}}'
  run bash "$SCRIPT" me/r
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(protection_sent | jq -cS .required_status_checks)" = \
    '{"checks":[{"app_id":15368,"context":"test"},{"context":"lint"}],"strict":true}' ] || { cat "$WRITES"; false; }
}

@test "protection that cannot be read is never replaced" {
  # Fails if a read error passes for an unprotected branch, which would drop its checks.
  FAKE_PROTECTION='{"message":"Server Error"}' run bash "$SCRIPT" me/r
  [ "$status" -ne 0 ] || false
  [ ! -s "$WRITES" ] || { cat "$WRITES"; false; }
}

@test "a repo with no commits is refused before anything changes" {
  # Fails if an empty repo ends up half configured.
  FAKE_BRANCH=no run bash "$SCRIPT" me/r
  [ "$status" -ne 0 ] || false
  [[ "$output" == *"push a first commit"* ]] || false
  [ ! -s "$WRITES" ] || false
}

# protected: answer reads with a branch protection that follows the policy, changed by $1 (jq).
protected() {
  export FAKE_PROTECTION_EXIT=0
  FAKE_PROTECTION="$(jq -c "${1:-.}" <<< '{"required_pull_request_reviews":{"required_approving_review_count":0},
    "enforce_admins":{"enabled":true},"required_linear_history":{"enabled":true},
    "required_conversation_resolution":{"enabled":true},"allow_force_pushes":{"enabled":false},
    "allow_deletions":{"enabled":false},"required_status_checks":{"strict":false,"checks":[]}}')"
  export FAKE_PROTECTION
}

@test "--check passes a repo that follows the policy, public or private" {
  # Fails if a compliant repo is reported, which would prompt in every session, or if a run
  # leaves its temporary folder behind.
  protected
  # macOS mktemp ignores TMPDIR without a template, so a stand-in makes the folder visible here.
  mkdir "$TEST_TMP/tmp"
  printf '#!/bin/sh\nexec /usr/bin/mktemp -d "$TEST_TMP/tmp/XXXXXX"\n' > "$TEST_TMP/bin/mktemp"
  chmod +x "$TEST_TMP/bin/mktemp"
  for v in public private; do
    FAKE_VISIBILITY=$v run bash "$SCRIPT" --check me/r
    [ "$status" -eq 0 ] && [ "$output" = "me/r follows the policies" ] || { echo "$v: $output"; false; }
  done
  [ -z "$(ls -A "$TEST_TMP/tmp")" ] || { echo "temporary folder left behind"; false; }
  [ ! -s "$WRITES" ] || false
}

@test "--check names each setting that differs, exits 1 and writes nothing" {
  # Fails if any one policy is not checked, or the check changes the repo.
  differs() { # differs <expected text>
    run bash "$SCRIPT" --check me/r
    [ "$status" -eq 1 ] && [[ "$output" == *"$1"* ]] && [ "$(grep -c '^- ' <<< "$output")" -eq 1 ] ||
      { echo "wanted one difference, $1; got $status: $output"; return 1; }
  }
  protected
  FAKE_SETTINGS='{"allow_squash_merge":false}' differs allow_squash_merge
  FAKE_SETTINGS='{"allow_merge_commit":true}' differs allow_merge_commit
  FAKE_SETTINGS='{"allow_rebase_merge":true}' differs allow_rebase_merge
  FAKE_SETTINGS='{"delete_branch_on_merge":false}' differs delete_branch_on_merge
  FAKE_SETTINGS='{"security_and_analysis":{"secret_scanning":{"status":"disabled"}}}' differs secret_scanning
  FAKE_SETTINGS='{"security_and_analysis":{"secret_scanning_push_protection":{"status":"disabled"}}}' differs secret_scanning_push_protection
  FAKE_ALERTS=off differs vulnerability-alerts
  FAKE_FIXES=false differs automated-security-fixes
  FAKE_REPORTING=false differs private-vulnerability-reporting
  for k in enforce_admins required_linear_history required_conversation_resolution; do
    protected ".$k.enabled = false"; differs "$k"
  done
  for k in allow_force_pushes allow_deletions; do
    protected ".$k.enabled = true"; differs "$k"
  done
  protected 'del(.required_pull_request_reviews)'; differs required_pull_request_reviews
  FAKE_PROTECTION_EXIT=1 FAKE_PROTECTION='{"message":"Branch not protected"}' differs "main is not protected"
  [ ! -s "$WRITES" ] || { cat "$WRITES"; false; }
}

@test "--check exits 2, not 1, when it cannot tell" {
  # Fails if an unreadable setting is reported as a difference, or passes as a match.
  FAKE_PROTECTION='{"message":"Not Found"}' run bash "$SCRIPT" --check me/r
  [ "$status" -eq 2 ] || { echo "protection: $status"; false; }
  protected
  FAKE_ALERTS=error run bash "$SCRIPT" --check me/r
  [ "$status" -eq 2 ] || { echo "alerts: $status"; false; }
  FAKE_BRANCH=no run bash "$SCRIPT" --check me/r
  [ "$status" -eq 2 ] || { echo "branch: $status"; false; }
  run bash "$SCRIPT" --check
  [ "$status" -eq 64 ] || { echo "usage: $status"; false; }
}

@test "an archived repo is refused, since nothing in it can be changed" {
  # Fails if the check reports differences no one can fix, or the apply tries to write.
  export FAKE_SETTINGS='{"archived":true,"allow_squash_merge":false}'
  for mode in --check ""; do
    run bash "$SCRIPT" $mode me/r
    [ "$status" -eq 2 ] && [[ "$output" == *"ARCHIVED"* ]] || { echo "$mode $status: $output"; false; }
  done
  [ ! -s "$WRITES" ] || false
}
