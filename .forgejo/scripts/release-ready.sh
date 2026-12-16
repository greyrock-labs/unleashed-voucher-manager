#!/usr/bin/env bash
# release-ready.sh <pr.json> <status.json> [now-epoch] decides whether the
# release pull request may merge itself. It prints the reason and exits 0 when
# it may, 1 when it may not.
#
# The PR must be open with no hold label, have been open for at least
# MIN_AGE_HOURS (default 24), and have a green combined commit status with at
# least one check reported. The wait is the window for a person to hold or close
# it. HOLD_LABEL defaults to "hold".
set -euo pipefail

pr="${1:?pr.json}"
status="${2:?status.json}"
now="${3:-$(date +%s)}"
min_hours="${MIN_AGE_HOURS:-24}"
hold="${HOLD_LABEL:-hold}"

not_ready() {
  echo "not ready: $1"
  exit 1
}

[[ "$(jq -r .state "$pr")" == "open" ]] || not_ready "the pull request is not open"

if jq -e --arg l "$hold" '.labels | map(.name) | index($l)' "$pr" >/dev/null; then
  not_ready "it has the \"$hold\" label"
fi

created="$(date -u -d "$(jq -r .created_at "$pr")" +%s)"
age=$((now - created))
if ((age < min_hours * 3600)); then
  not_ready "open for $((age / 3600))h, needs ${min_hours}h"
fi

[[ "$(jq '.statuses | length' "$status")" -gt 0 ]] || not_ready "no checks reported"
state="$(jq -r .state "$status")"
[[ "$state" == "success" ]] || not_ready "checks are $state"

echo "ready: open for $((age / 3600))h, checks green, no hold"
