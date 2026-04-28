#!/usr/bin/env bash
# Single launcher: load .env, ensure the Tinfoil proxy is running,
# then hand control to OpenCode.
#
# Run this from anywhere — it always operates relative to the repo
# root so OpenCode picks up the project-local opencode.json.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$REPO_ROOT"

# 1. Load secrets from .env (if present).
if [ ! -f .env ]; then
  echo "error: .env not found at $REPO_ROOT/.env"
  echo "       copy .env.example to .env and fill in TINFOIL_API_KEY."
  exit 1
fi
set -a
# shellcheck disable=SC1091
source .env
set +a

: "${TINFOIL_API_KEY:?TINFOIL_API_KEY is empty — fill it in inside .env}"

# 2. Make sure the Tinfoil proxy is up. Idempotent: if already
#    running, the script exits 0 immediately.
PROXY_LOG="${TMPDIR:-/tmp}/tinfoil-proxy.log"
if ! lsof -i :9099 >/dev/null 2>&1; then
  echo "starting tinfoil proxy in background (logs: $PROXY_LOG) ..."
  nohup "$REPO_ROOT/scripts/tinfoil-proxy.sh" >"$PROXY_LOG" 2>&1 &
  # Give the proxy a moment to bind the port before opencode opens a connection.
  for _ in 1 2 3 4 5; do
    if lsof -i :9099 >/dev/null 2>&1; then break; fi
    sleep 1
  done
  if ! lsof -i :9099 >/dev/null 2>&1; then
    echo "error: tinfoil proxy failed to start. See $PROXY_LOG"
    exit 1
  fi
fi

# 3. Launch OpenCode.
exec opencode "$@"
