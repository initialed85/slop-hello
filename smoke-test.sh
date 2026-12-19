#!/usr/bin/env bash
# Smoke test for the slop-hello image: build it, run it, and check the things
# that are easy to get quietly wrong - that it serves 200 on /, that /healthz
# answers, and that it does so as a non-root user on port 8080.
#
# Usage: ./smoke-test.sh [image-tag]
set -euo pipefail

TAG="${1:-slop-hello:smoke}"
PORT="${SLOP_HELLO_PORT:-18080}"
CONTAINER="slop-hello-smoke-$$"
FAILED=0

# Both scratch files are created up front so the exit trap can always clean
# them up, even if the script dies half way through.
BODY=$(mktemp)
SERVED=$(mktemp)

cleanup() {
  docker rm -f "$CONTAINER" >/dev/null 2>&1 || true
  rm -f "$BODY" "$SERVED"
}
trap cleanup EXIT

check() {
  local name="$1"
  shift
  if "$@" >/dev/null 2>&1; then
    echo "ok   - $name"
  else
    echo "FAIL - $name"
    FAILED=1
  fi
}

echo "== build =="
docker build -t "$TAG" .

echo "== run =="
docker run -d --name "$CONTAINER" -p "$PORT:8080" "$TAG" >/dev/null

# Wait for nginx to come up rather than sleeping a fixed amount.
UP=0
for _ in $(seq 1 30); do
  if curl -fsS "http://localhost:$PORT/healthz" >/dev/null 2>&1; then UP=1; break; fi
  sleep 0.5
done

if [ "$UP" -eq 0 ]; then
  echo "FAIL - no response from http://localhost:$PORT/healthz after 15s"
  echo "       (is the image listening on 8080? the port map is $PORT:8080)"
  docker logs "$CONTAINER" 2>&1 | tail -20
  exit 1
fi

# http_code: status code for a URL, or 000 if the request could not be made.
# Never let curl's exit status kill the script - a failed request is a failed
# check, and we want to see every check, not just the first one.
http_code() {
  curl -sS -o "$2" -w '%{http_code}' "$1" 2>/dev/null || printf '000'
}

echo "== checks =="

check "GET / returns 200" test "$(http_code "http://localhost:$PORT/" "$BODY")" = "200"
check "body contains 'Hello, World'" grep -q "Hello, World" "$BODY"

check "GET /healthz returns 200" \
  test "$(http_code "http://localhost:$PORT/healthz" /dev/null)" = "200"

check "GET /nonexistent returns 404" \
  test "$(http_code "http://localhost:$PORT/nonexistent" /dev/null)" = "404"

# The whole point of the base image: nginx runs as the unprivileged nginx user.
uid=$(docker exec "$CONTAINER" id -u)
check "runs as non-root (uid=$uid, expected 101)" test "$uid" = "101"

# Port 80 must stay closed: it is the whole reason the image is unprivileged.
if docker exec "$CONTAINER" wget -q -O- http://127.0.0.1:80/ >/dev/null 2>&1; then
  echo "FAIL - port 80 is open (expected closed)"
  FAILED=1
else
  echo "ok   - port 80 is closed"
fi

# Nothing machine-specific should have made it into the image: the served files
# are hand-written, so an absolute local path in them would mean a build leaked
# something it should not have.
docker exec "$CONTAINER" cat /usr/share/nginx/html/index.html >"$SERVED"
if grep -q '/home/\|/Users/' "$SERVED"; then
  echo "FAIL - served page contains an absolute local path"
  FAILED=1
else
  echo "ok   - served page contains no absolute local paths"
fi

echo
if [ "$FAILED" -eq 0 ]; then
  echo "PASS"
else
  echo "FAILED"
  exit 1
fi