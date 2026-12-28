#!/usr/bin/env bash
# commit-as-app.sh <branch> <message> [push option...] commits what is staged as
# the release App and pushes it to that branch. CI runs on a commit pushed with
# the App's token, which it would not with the workflow's automatic token.
#
# Needs GITHUB_REPOSITORY, GH_TOKEN (the release App's token) and APP_SLUG (the
# App's name in URLs).
set -euo pipefail

branch="${1:?usage: $0 <branch> <message> [push option...]}"
message="${2:?usage: $0 <branch> <message> [push option...]}"
shift 2
: "${GITHUB_REPOSITORY:?}" "${GH_TOKEN:?}" "${APP_SLUG:?}"

bot="${APP_SLUG}[bot]"
id="$(gh api "users/${APP_SLUG}%5Bbot%5D" --jq .id)"

git -c user.name="$bot" -c user.email="$id+$bot@users.noreply.github.com" -c commit.gpgsign=false \
  commit -q -m "$message"
# gh hands git the token, so it is in no URL, command line or config file.
git -c credential.helper= -c credential.helper='!gh auth git-credential' \
  push -q "$@" "https://github.com/$GITHUB_REPOSITORY.git" "HEAD:refs/heads/$branch"
