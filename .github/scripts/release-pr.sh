#!/usr/bin/env bash
# release-pr.sh [--force] keeps the release/next branch and its pull request in
# step with main. An open release PR stays open and is refreshed; only a person
# closes it. Without one, a PR opens only when something releasable is pending,
# or with --force, which releases at least a patch regardless.
#
# Needs GITHUB_REPOSITORY, GH_TOKEN (the release App's token) and APP_SLUG (the
# App's name in URLs).
set -euo pipefail

: "${GITHUB_REPOSITORY:?}" "${GH_TOKEN:?}" "${APP_SLUG:?}"

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_api="repos/$GITHUB_REPOSITORY"
branch="release/next"

# A merged release PR leaves an untagged version at the top of CHANGELOG.md
# until the Release workflow tags it. Opening a new PR now would repeat it.
if "$here/release-version.sh" pending; then
  echo "$("$here/release-version.sh" top) is merged and waiting for the Release workflow; nothing to do."
  exit 0
fi

pr="$(gh api "$repo_api/pulls?state=open&head=${GITHUB_REPOSITORY%%/*}:$branch" --jq '.[0].number // empty')"

force=()
if [[ "${1:-}" == "--force" || -n "$pr" ]]; then
  force=(--force)
fi
version="$("$here/next-version.sh" "${force[@]}")"

if [[ -z "$version" ]]; then
  echo "Nothing releasable since the last version tag."
  exit 0
fi

git switch -q -C "$branch"
"$here/update-changelog.sh" "$version"
git add CHANGELOG.md
"$here/commit-as-app.sh" "$branch" "chore(release): $version" --force

notes="$("$here/release-version.sh" notes)"
title="chore(release): $version"

if [[ -n "$pr" ]]; then
  gh api --silent -X PATCH "$repo_api/pulls/$pr" -f title="$title" -f body="$notes"
  echo "Updated release PR #$pr for $version."
else
  pr="$(gh api "$repo_api/pulls" -f title="$title" -f body="$notes" -f head="$branch" -f base=main --jq .number)"
  echo "Opened release PR #$pr for $version."
fi
