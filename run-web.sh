#!/usr/bin/env bash
# Web launcher: load .env, ensure the Tinfoil proxy is running, then
# hand control to `opencode web` bound to this host's Tailscale IPv4
# address. Designed to be reached from another device on the same
# tailnet (e.g. a phone) via http://<tailnet-ip>:<port>.
#
# Sibling of ./run.sh — same .env, same proxy, same project config.
# Only the frontend differs.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$REPO_ROOT"

# 1. Load secrets from .env.
if [ ! -f .env ]; then
  echo "error: .env not found at $REPO_ROOT/.env"
  echo "       copy .env.example to .env and fill in TINFOIL_API_KEY and OPENCODE_SERVER_PASSWORD."
  exit 1
fi
set -a
# shellcheck disable=SC1091
source .env
set +a

: "${TINFOIL_API_KEY:?TINFOIL_API_KEY is empty — fill it in inside .env}"
: "${OPENCODE_SERVER_PASSWORD:?OPENCODE_SERVER_PASSWORD is empty — set it in .env (gates HTTP basic auth on the web UI)}"

# 2. Resolve bind host. Prefer explicit override; otherwise use the
#    machine's Tailscale IPv4. Binding only to the tailnet keeps the
#    listener off LAN/Wi-Fi.
if [ -n "${OPENCODE_WEB_HOST:-}" ]; then
  BIND_HOST="$OPENCODE_WEB_HOST"
else
  if ! command -v tailscale >/dev/null 2>&1; then
    echo "error: tailscale CLI not found on PATH."
    echo "       install Tailscale (https://tailscale.com/download) or set OPENCODE_WEB_HOST in .env to bind manually."
    exit 1
  fi
  BIND_HOST="$(tailscale ip -4 2>/dev/null | head -n1 || true)"
  if [ -z "$BIND_HOST" ]; then
    echo "error: \`tailscale ip -4\` returned nothing."
    echo "       confirm the Tailscale daemon is running and this device is signed in (\`tailscale status\`)."
    exit 1
  fi
fi

BIND_PORT="${OPENCODE_WEB_PORT:-4096}"

# 3. Make sure the Tinfoil proxy is up. Idempotent.
PROXY_LOG="${TMPDIR:-/tmp}/tinfoil-proxy.log"
if ! lsof -i :9099 >/dev/null 2>&1; then
  echo "starting tinfoil proxy in background (logs: $PROXY_LOG) ..."
  nohup "$REPO_ROOT/scripts/tinfoil-proxy.sh" >"$PROXY_LOG" 2>&1 &
  for _ in 1 2 3 4 5; do
    if lsof -i :9099 >/dev/null 2>&1; then break; fi
    sleep 1
  done
  if ! lsof -i :9099 >/dev/null 2>&1; then
    echo "error: tinfoil proxy failed to start. See $PROXY_LOG"
    exit 1
  fi
fi

# 4. Launch opencode web. Server reads OPENCODE_SERVER_PASSWORD from
#    the environment (already exported above). Username defaults to
#    `opencode` unless OPENCODE_SERVER_USERNAME is set.
echo "opencode web → http://${BIND_HOST}:${BIND_PORT}"
echo "auth: basic (username: ${OPENCODE_SERVER_USERNAME:-opencode}, password: from .env)"

exec opencode web \
  --hostname "$BIND_HOST" \
  --port "$BIND_PORT" \
  "$@"
