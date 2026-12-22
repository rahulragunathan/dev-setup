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
  repos/me/r) jq -r "$filter" <<< "{\"visibility\":\"$FAKE_VISIBILITY\",\"default_branch\":\"main\"}" ;;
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
  for f in allow_squash_merge=true allow_merge_commit=false allow_rebase_merge=false delete_branch_on_merge=true; do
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
