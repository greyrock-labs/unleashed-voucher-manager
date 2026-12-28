#!/usr/bin/env bash
# release-ready.sh <pr.json> [now-epoch] decides whether the release pull
# request may merge itself. It prints the reason and exits 0 when it may, 1 when
# it may not.
#
# The PR must be open with no hold label, have been open for at least
# MIN_AGE_HOURS (default 24), and have the merge state "clean": no conflicts,
# every check green and the rules on main met. The wait is the window for a
# person to hold or close it. HOLD_LABEL defaults to "hold".
set -euo pipefail

pr="${1:?pr.json}"
now="${2:-$(date +%s)}"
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

state="$(jq -r .mergeable_state "$pr")"
[[ "$state" == "clean" ]] || not_ready "its merge state is $state, not clean"

echo "ready: open for $((age / 3600))h, checks green, no hold"
