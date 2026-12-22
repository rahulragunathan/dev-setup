#!/usr/bin/env bash
# Applies this account's GitHub policies to one repo, or with --check lists what differs.
# A personal account has no defaults for these. Safe to rerun on a repo whose settings drifted.
#   repo-policies.sh [--check] <owner/repo>
# Exit 0 when applied, or when the check finds no difference; 1 when it finds one; 2 when
# GitHub cannot be read; 64 on usage.
set -euo pipefail

CHECK=0
if [ "${1:-}" = --check ]; then CHECK=1; shift; fi
[ $# -eq 1 ] || { echo "usage: repo-policies.sh [--check] <owner/repo>" >&2; exit 64; }
NAME="$1" REPO="repos/$1"
unreadable() { echo "$1" >&2; exit 2; }

MERGE='{"allow_squash_merge": true, "allow_merge_commit": false, "allow_rebase_merge": false,
  "delete_branch_on_merge": true}'
SECRETS='{"secret_scanning": {"status": "enabled"}, "secret_scanning_push_protection": {"status": "enabled"}}'
BRANCH_RULES='{"enforce_admins": true, "required_linear_history": true,
  "required_conversation_resolution": true, "allow_force_pushes": false, "allow_deletions": false}'

# One read answers for the repo itself: a line of facts, then a line for each setting that differs.
INFO="$(gh api "$REPO" --jq ". as \$got | \"\(.visibility) \(.default_branch) \(.archived)\",
  ($MERGE | to_entries[] | select(\$got[.key] != .value) | \"- \(.key) should be \(.value)\"),
  (select(.visibility == \"public\") | .security_and_analysis as \$on | $SECRETS | to_entries[]
    | select(\$on[.key].status != .value.status) | \"- \(.key) should be on\")")" ||
  unreadable "CANNOT READ $NAME"
read -r VISIBILITY BRANCH ARCHIVED <<< "$INFO"
[ "$ARCHIVED" != true ] || unreadable "$NAME IS ARCHIVED, so its settings cannot change"

has_branch() {
  gh api "$REPO/branches/$BRANCH" --silent ||
    unreadable "NO $BRANCH BRANCH IN $NAME: push a first commit, then rerun"
}

# protection: print what a jq filter makes of the branch protection, or nothing when there is none.
protection() {
  local out
  if out="$(gh api "$REPO/branches/$BRANCH/protection" --jq "$1" 2>/dev/null)"; then
    printf '%s' "$out"
  else
    [[ "$out" == *"Branch not protected"* ]] || unreadable "CANNOT READ THE PROTECTION OF $NAME: $out"
  fi
}

# feature: succeed when a feature is on. GitHub answers 204 or {"enabled": …}, and 404 for off.
feature() {
  local out
  if out="$(gh api "$REPO/$1" --jq .enabled 2>/dev/null)"; then
    [ "$out" != false ]
  else
    [[ "$out" == *'"status":"404"'* ]] || unreadable "CANNOT READ $1 OF $NAME: $out"
    return 1
  fi
}

protection_differences() {
  local rules
  # `|| exit`, because set -e does not reach a nested $(…) in macOS's bash 3.2.
  rules="$(protection "$BRANCH_RULES as \$want | . as \$got
    | (\$want | to_entries[] | select(\$got[.key].enabled != .value) | \"- \(.key) should be \(.value)\"),
      (select(.required_pull_request_reviews.required_approving_review_count != 0)
        | \"- required_pull_request_reviews should require a PR and no approvals\"),
      \"read\"")" || exit
  # The trailing "read" tells a protection that matches from a branch that has none.
  if [ -z "$rules" ]; then echo "- $BRANCH is not protected"; else grep -v '^read$' <<< "$rules" || true; fi
}

# The reads run together: one at a time, they take most of three seconds.
differences() {
  local f pid pids="" features="vulnerability-alerts automated-security-fixes"
  [ "$VISIBILITY" != public ] || features="$features private-vulnerability-reporting"
  dir="$(mktemp -d)" || exit   # not local: the trap runs after this function has returned
  trap 'rm -rf "$dir"' EXIT
  has_branch & pids="$!"
  protection_differences > "$dir/protection" & pids="$pids $!"
  for f in $features; do
    { feature "$f" || echo "- $f should be on"; } > "$dir/$f" & pids="$pids $!"
  done
  for pid in $pids; do wait "$pid" || exit 2; done
  tail -n +2 <<< "$INFO"
  cat "$dir"/*
}

if [ "$CHECK" = 1 ]; then
  FOUND="$(differences)"
  [ -n "$FOUND" ] || { echo "$NAME follows the policies"; exit 0; }
  printf '%s differs from the policies:\n%s\n' "$NAME" "$FOUND"
  exit 1
fi

has_branch

# The write below replaces the whole protection, so the checks a repo requires are carried over.
CHECKS="$(protection '.required_status_checks | if . then
    {strict, checks: [.checks[] | {context} + (if .app_id then {app_id} else {} end)]}
  else null end | tojson')"

gh api -X PATCH "$REPO" --silent --input - <<< "$MERGE"

# No approving review is required: a sole owner cannot approve their own PR.
gh api -X PUT "$REPO/branches/$BRANCH/protection" --silent --input - <<JSON
{"required_status_checks": ${CHECKS:-null},
 "required_pull_request_reviews": {"required_approving_review_count": 0},
 "restrictions": null,
 ${BRANCH_RULES#\{}
JSON

gh api -X PUT "$REPO/vulnerability-alerts" --silent
gh api -X PUT "$REPO/automated-security-fixes" --silent

# GitHub offers these on a personal account's public repos only.
if [ "$VISIBILITY" = public ]; then
  gh api -X PATCH "$REPO" --silent --input - <<< "{\"security_and_analysis\": $SECRETS}"
  gh api -X PUT "$REPO/private-vulnerability-reporting" --silent
fi
echo "policies applied to $NAME ($VISIBILITY, $BRANCH)"
