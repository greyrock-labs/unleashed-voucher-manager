#!/usr/bin/env bash
# auto-release.sh merges the open release pull request when release-ready.sh
# says it may, which runs the Publish release workflow. Without a release PR
# there is nothing to do. A person stops it by labelling the PR "hold" or
# closing it.
#
# Needs GITHUB_REPOSITORY and GH_TOKEN (the release App's token: a merge with the
# workflow's automatic token would not start the Publish release workflow).
set -euo pipefail

: "${GITHUB_REPOSITORY:?}" "${GH_TOKEN:?}"

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_api="repos/$GITHUB_REPOSITORY"
branch="release/next"

pr="$(mktemp)"
trap 'rm -f "$pr"' EXIT

number="$(gh api "$repo_api/pulls?state=open&head=${GITHUB_REPOSITORY%%/*}:$branch" --jq '.[0].number // empty')"
if [[ -z "$number" ]]; then
  echo "No open release pull request."
  exit 0
fi

# GitHub works out whether a pull request can merge after the first request for
# it, and answers "unknown" until then.
for _ in 1 2 3 4 5 6; do
  gh api "$repo_api/pulls/$number" >"$pr"
  [[ "$(jq -r .mergeable_state "$pr")" == "unknown" ]] || break
  sleep 5
done

if ! reason="$("$here/release-ready.sh" "$pr")"; then
  echo "Release PR #$number: $reason"
  exit 0
fi

echo "Release PR #$number: $reason. Merging."
# With the commit that was checked, so a later push is never merged unseen.
gh api --silent -X PUT "$repo_api/pulls/$number/merge" \
  -f merge_method=squash -f sha="$(jq -r .head.sha "$pr")"
echo "Merged release PR #$number."
