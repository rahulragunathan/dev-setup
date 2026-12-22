#!/usr/bin/env bash
# SessionStart hook: tells Claude when the current repo's GitHub settings differ from the policies.
#
# Runs in the background and only reads. It speaks up only about a difference: a match is not
# checked again for a week, and anything it cannot tell is left for the next session.
set -uo pipefail
# An app started from the Dock does not have Homebrew's folders on its PATH.
PATH="$PATH:/opt/homebrew/bin:/usr/local/bin"

url="$(git remote get-url origin 2>/dev/null)" || exit 0
[[ "$url" =~ ^(git@github\.com:|https://github\.com/)([A-Za-z0-9-]+)/([A-Za-z0-9._-]+)$ ]] || exit 0
owner="${BASH_REMATCH[2]}" name="${BASH_REMATCH[3]%.git}"
[ "$owner" = "$(gh config get -h github.com user 2>/dev/null)" ] || exit 0

stamp="$HOME/.cache/dev-setup/repo-policies/$owner/$name"
[ -z "$(find "$stamp" -mtime -7 2>/dev/null)" ] || exit 0

# -P, because the skill is reached through a link: a plain `..` is the folder that holds the link.
root="$(CDPATH='' cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
found="$(bash "$root/repo-policies.sh" --check "$owner/$name" 2>/dev/null)"
case $? in
  0) mkdir -p "$(dirname -- "$stamp")" && touch "$stamp" ;;
  1) printf '%s\n\n%s\n' "$found" "This is from the user's own session hook. In your next response, mention it in a line or two and offer to run the fix. Do not run it until the user agrees: bash \"$root/repo-policies.sh\" $owner/$name" |
       python3 -I -c 'import json, sys; print(json.dumps({"hookSpecificOutput": {"hookEventName": "SessionStart", "additionalContext": sys.stdin.read()}}))' ;;
esac
exit 0
