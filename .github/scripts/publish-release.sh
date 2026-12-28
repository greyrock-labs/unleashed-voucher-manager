#!/usr/bin/env bash
# publish-release.sh vX.Y.Z publishes the release notes from CHANGELOG.md as a
# GitHub release, which also tags the current commit. It skips a release that
# already exists, so a failed run can be re-run.
#
# Needs GITHUB_REPOSITORY and GH_TOKEN (the release App's token).
set -euo pipefail

version="${1:?usage: $0 vX.Y.Z}"
: "${GITHUB_REPOSITORY:?}" "${GH_TOKEN:?}"

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if gh release view "$version" -R "$GITHUB_REPOSITORY" >/dev/null 2>&1; then
  echo "Release $version already exists."
  exit 0
fi

"$here/release-version.sh" notes \
  | gh release create "$version" -R "$GITHUB_REPOSITORY" --target "$(git rev-parse HEAD)" \
    --title "$version" --notes-file -
echo "Published the release $version."
