#!/usr/bin/env bash
# Start the Tinfoil CLI proxy on localhost:9099 (idempotent).
#
# Auto-loads ./.env (relative to the repo root) so users only have to
# put their key in one place. The proxy itself is credential-agnostic
# per the tinfoil-cli README — it passes the Authorization header
# through to the enclave. We validate TINFOIL_API_KEY here as a
# fail-fast guard for downstream clients (OpenCode, curl) that need
# it to authenticate. Starting the proxy without the key would "work"
# but every downstream call would 401, which is harder to debug.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
if [ -f "$REPO_ROOT/.env" ]; then
  set -a
  # shellcheck disable=SC1091
  source "$REPO_ROOT/.env"
  set +a
fi

if lsof -i :9099 >/dev/null 2>&1; then
  echo "Tinfoil proxy already running on :9099"
  exit 0
fi

: "${TINFOIL_API_KEY:?TINFOIL_API_KEY must be set (put it in .env at the repo root)}"

exec tinfoil proxy \
  -e inference.tinfoil.sh \
  -r tinfoilsh/confidential-model-router \
  -b 127.0.0.1 \
  -p 9099
