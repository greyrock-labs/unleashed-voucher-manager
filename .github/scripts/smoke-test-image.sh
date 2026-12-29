#!/usr/bin/env bash
# smoke-test-image.sh <image> starts the image and checks that it works as far
# as it can without a controller: both pages answer, the backend keeps
# retrying a failed connection and sharp loads. The image's own health check can't pass here, because the backend
# listens only once it has reached a controller. Prints the container's log and
# exits 1 on a failure.
set -euo pipefail

image="${1:?image}"
container="smoke-test-$$"
log="$(mktemp)"

# Nothing listens on port 9 in the container, so the connection fails at once.
# Runs in the foreground of a background job, so the log survives a container
# that exits at once.
docker run --rm --name "$container" --publish 127.0.0.1::3000 \
  --env UNLEASHED_URL=http://127.0.0.1:9 \
  --env UNLEASHED_USERNAME=test \
  --env UNLEASHED_PASSWORD=test \
  --env UNLEASHED_SSID=test \
  "$image" >"$log" 2>&1 &
run=$!
trap 'docker stop -t 5 "$container" >/dev/null 2>&1 || true; rm -f "$log"' EXIT

fail() {
  cat "$log" >&2
  echo "smoke test failed: $1" >&2
  exit 1
}

deadline=$((SECONDS + 30))
until address="$(docker port "$container" 3000 2>/dev/null)"; do
  kill -0 "$run" 2>/dev/null || fail "the container exited"
  ((SECONDS < deadline)) || fail "the container did not start"
  sleep 1
done
address="${address%%$'\n'*}"

# The first page waits for the frontend to start. A redirect or a
# page that stops halfway does not count.
for path in / /welcome; do
  until status="$(curl --silent --max-time 5 --output /dev/null --write-out '%{http_code}' "http://$address$path")" && [[ "$status" == 200 ]]; do
    kill -0 "$run" 2>/dev/null || fail "the container exited"
    ((SECONDS < deadline)) || fail "$path did not load with status 200"
    sleep 1
  done
  echo "ok: $path answers"
done

# It logs this after each failed attempt, so the second line proves a retry.
until (($(grep -cF "Retrying the connection" "$log") >= 2)); do
  ((SECONDS < deadline)) || fail "the backend did not retry the connection"
  sleep 1
done

# The container stays up on the frontend alone, so look for the backend itself.
docker top "$container" | grep -qF ./backend || fail "the backend is not running"
echo "ok: the backend retries a failed connection"

timeout 10 docker exec --workdir /app/frontend "$container" node -e 'require("sharp")' || fail "sharp does not load"
echo "ok: sharp loads"
