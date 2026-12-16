#!/usr/bin/env bash
# auto-release.sh merges the open release pull request when release-ready.sh
# says it may, which runs the Publish release workflow. Without a release PR
# there is nothing to do. A person stops it by labelling the PR "hold" or
# closing it.
#
# Needs FORGEJO_SERVER_URL, FORGEJO_REPOSITORY and RELEASE_BOT_TOKEN.
set -euo pipefail

: "${FORGEJO_SERVER_URL:?}" "${FORGEJO_REPOSITORY:?}" "${RELEASE_BOT_TOKEN:?}"

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_api="$FORGEJO_SERVER_URL/api/v1/repos/$FORGEJO_REPOSITORY"
branch="release/next"

call() {
  local method="$1" url="$2"
  shift 2
  curl -sS --fail-with-body -X "$method" -H "Authorization: token $RELEASE_BOT_TOKEN" \
    -H "Content-Type: application/json" "$url" "$@" \
    || { echo "Forgejo API call failed: $method $url" >&2; return 1; }
}

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

number="$(call GET "$repo_api/pulls?state=open&limit=50" \
  | jq -r --arg b "$branch" '[.[] | select(.head.ref == $b)][0].number // empty')"
if [[ -z "$number" ]]; then
  echo "No open release pull request."
  exit 0
fi

call GET "$repo_api/pulls/$number" >"$work/pr.json"
sha="$(jq -r .head.sha "$work/pr.json")"
call GET "$repo_api/commits/$sha/status" >"$work/status.json"

if ! reason="$("$here/release-ready.sh" "$work/pr.json" "$work/status.json")"; then
  echo "Release PR #$number: $reason"
  exit 0
fi

echo "Release PR #$number: $reason. Merging."
call POST "$repo_api/pulls/$number/merge" \
  -d '{"Do": "squash", "delete_branch_after_merge": true}' >/dev/null
echo "Merged release PR #$number."
