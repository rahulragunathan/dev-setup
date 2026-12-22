#!/usr/bin/env bash
# Applies this account's GitHub policies to one repo: repo-policies.sh <owner/repo>
# A personal account has no defaults for these. Safe to rerun on a repo whose settings drifted.
set -euo pipefail
REPO="repos/${1:?usage: repo-policies.sh <owner/repo>}"

read -r VISIBILITY BRANCH < <(gh api "$REPO" --jq '"\(.visibility) \(.default_branch)"') ||
  { echo "CANNOT READ $1" >&2; exit 1; }
gh api "$REPO/branches/$BRANCH" --silent ||
  { echo "NO $BRANCH BRANCH IN $1: push a first commit, then rerun" >&2; exit 1; }

# The write below replaces the whole protection, so the checks a repo requires are carried over.
if ! CHECKS="$(gh api "$REPO/branches/$BRANCH/protection" --jq '.required_status_checks | if . then
    {strict, checks: [.checks[] | {context} + (if .app_id then {app_id} else {} end)]}
  else null end | tojson' 2>/dev/null)"; then
  [[ "$CHECKS" == *"Branch not protected"* ]] ||
    { echo "CANNOT READ THE PROTECTION OF $1: $CHECKS" >&2; exit 1; }
  CHECKS=null
fi

gh api -X PATCH "$REPO" --silent -F allow_squash_merge=true -F allow_merge_commit=false \
  -F allow_rebase_merge=false -F delete_branch_on_merge=true

# No approving review is required: a sole owner cannot approve their own PR.
gh api -X PUT "$REPO/branches/$BRANCH/protection" --silent --input - <<JSON
{
  "required_status_checks": $CHECKS,
  "required_pull_request_reviews": {"required_approving_review_count": 0},
  "enforce_admins": true,
  "required_linear_history": true,
  "required_conversation_resolution": true,
  "allow_force_pushes": false,
  "allow_deletions": false,
  "restrictions": null
}
JSON

gh api -X PUT "$REPO/vulnerability-alerts" --silent
gh api -X PUT "$REPO/automated-security-fixes" --silent

# GitHub offers these on a personal account's public repos only.
if [ "$VISIBILITY" = public ]; then
  gh api -X PATCH "$REPO" --silent --input - <<'JSON'
{"security_and_analysis": {"secret_scanning": {"status": "enabled"},
  "secret_scanning_push_protection": {"status": "enabled"}}}
JSON
  gh api -X PUT "$REPO/private-vulnerability-reporting" --silent
fi
echo "policies applied to $1 ($VISIBILITY, $BRANCH)"
