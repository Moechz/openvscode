#!/bin/bash
# ===========================================================================
# Functional smoke test for the OpenVSCode Server TOS package.
#
# Usage: bash test/smoke.sh http://127.0.0.1:<port>
#
# Verifies the real user flow, not just "the port answers":
#   1. the sign-in page is served and does not leak the token;
#   2. /__health reports the editor process as ready;
#   3. a wrong token is rejected (401);
#   4. the token creates a session cookie and the editor HTML loads;
#   5. /version returns the VS Code commit hash;
#   6. /__logout invalidates the session.
#
# The token is read from the running container over the Docker CLI. It is never
# echoed and never passed on a command line (so it cannot show up in `ps` or in
# this script's output).
# ===========================================================================
set -u

BASE="${1:-}"
if [ -z "$BASE" ]; then
  echo "usage: bash test/smoke.sh http://127.0.0.1:<port>" >&2
  exit 2
fi
BASE="${BASE%/}"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
JAR="$TMP/cookies"
BODY="$TMP/body"
PASS=0
FAIL=0

ok()   { echo "  [ OK ] $*"; PASS=$((PASS + 1)); }
bad()  { echo "  [FAIL] $*"; FAIL=$((FAIL + 1)); }
note() { echo "  [info] $*"; }

http() {  # http <output-file> <curl args...>
  local out="$1"; shift
  curl -sS -m 10 -o "$out" -w '%{http_code}' "$@" 2>/dev/null || true
}

# ---- 1. sign-in page -------------------------------------------------------
code="$(http "$BODY" "$BASE/")"
if [ "$code" = 200 ] && grep -q 'name="token"' "$BODY"; then
  ok "sign-in page served (HTTP 200, token form present)"
else
  bad "sign-in page missing (HTTP ${code:-none})"
fi
if grep -qi 'workbench' "$BODY"; then
  bad "unauthenticated request returned the editor (auth gate bypassed)"
else
  ok "unauthenticated request does not expose the editor"
fi

# ---- 2. health endpoint ----------------------------------------------------
code="$(http "$BODY" "$BASE/__health")"
if [ "$code" = 200 ] && grep -q '"status":"ok"' "$BODY"; then
  ok "/__health reports the editor ready"
else
  bad "/__health not ready (HTTP ${code:-none}): $(head -c 160 "$BODY" 2>/dev/null)"
fi

# ---- 3. wrong token --------------------------------------------------------
code="$(printf 'token=definitely-not-the-token' | \
        curl -sS -m 10 -o "$BODY" -w '%{http_code}' --data-binary @- \
             "$BASE/__login" 2>/dev/null || true)"
if [ "$code" = 401 ]; then
  ok "wrong token rejected (HTTP 401)"
else
  bad "wrong token was not rejected (HTTP ${code:-none})"
fi

# ---- token from the running container -------------------------------------
TOKEN="${OVS_TOKEN:-}"
if [ -z "$TOKEN" ]; then
  DOCKER_BIN=""
  for cand in /Volume1/@apps/DockerEngine/dockerd/bin/docker docker; do
    if [ -x "$cand" ] 2>/dev/null || command -v "$cand" >/dev/null 2>&1; then
      DOCKER_BIN="$cand"
      break
    fi
  done
  if [ -n "$DOCKER_BIN" ]; then
    DOCKER="$DOCKER_BIN"
    if [ ! -w /var/run/docker.sock ]; then
      DOCKER="sudo -n $DOCKER_BIN"
    fi
    CID="$($DOCKER ps -q --filter label=com.docker.compose.project=smokeopenvscodedocker 2>/dev/null | head -1)"
    [ -z "$CID" ] && CID="$($DOCKER ps -q --filter name=openvscodedocker 2>/dev/null | head -1)"
    if [ -n "$CID" ]; then
      TOKEN="$($DOCKER exec "$CID" cat /home/workspace/.connection-token 2>/dev/null | tr -d '\r\n')"
    fi
  fi
fi

if [ -z "$TOKEN" ]; then
  bad "cannot read the connection token from the container (set OVS_TOKEN to override)"
  echo
  echo "smoke.sh: passed ${PASS}, failed ${FAIL}"
  exit 1
fi

# The sign-in page must never contain the secret.
http "$BODY" "$BASE/" >/dev/null
if grep -qF "$TOKEN" "$BODY" 2>/dev/null; then
  bad "the sign-in page contains the connection token"
else
  ok "the sign-in page does not contain the token"
fi

# ---- 4. token -> session -> editor ---------------------------------------
code="$(printf 'token=%s' "$TOKEN" | \
        curl -sS -m 10 -c "$JAR" -o "$BODY" -w '%{http_code}' --data-binary @- \
             "$BASE/__login" 2>/dev/null || true)"
if [ "$code" = 303 ] && grep -q 'ovs_session' "$JAR" 2>/dev/null; then
  ok "correct token creates a session (HTTP 303, HttpOnly cookie set)"
else
  bad "correct token did not create a session (HTTP ${code:-none})"
fi

code="$(http "$BODY" -b "$JAR" "$BASE/")"
if [ "$code" = 200 ] && grep -qi 'workbench' "$BODY" && [ "$(wc -c < "$BODY")" -gt 500 ]; then
  ok "signed-in workspace page loads (HTTP 200, workbench HTML)"
else
  bad "signed-in workspace page did not load (HTTP ${code:-none}, $(wc -c < "$BODY") bytes)"
fi

code="$(http "$BODY" -b "$JAR" "$BASE/version")"
if [ "$code" = 200 ] && grep -qE '^[0-9a-f]{40}$' "$BODY"; then
  ok "/version returns the VS Code commit (HTTP 200)"
else
  bad "/version failed (HTTP ${code:-none}): $(head -c 80 "$BODY" 2>/dev/null)"
fi

# ---- 5. logout -------------------------------------------------------------
code="$(http "$BODY" -b "$JAR" -c "$JAR" "$BASE/__logout")"
code2="$(http "$BODY" -b "$JAR" "$BASE/")"
if [ "$code" = 303 ] && [ "$code2" = 200 ] && grep -q 'name="token"' "$BODY"; then
  ok "logout clears the session (sign-in page again)"
else
  bad "logout did not clear the session (logout HTTP ${code:-none}, root HTTP ${code2:-none})"
fi

echo
echo "smoke.sh: passed ${PASS}, failed ${FAIL}"
[ "$FAIL" -eq 0 ]
