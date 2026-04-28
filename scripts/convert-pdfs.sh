#!/usr/bin/env bash
# Convert any PDFs in documents-from-user/pdfs/ that don't yet have a
# corresponding .md in documents-from-user/pdfs-converted/, using
# Tinfoil's docling endpoint via the local proxy.
#
# Idempotent: existing .md outputs are skipped.
#
# Requires:
# - .env with TINFOIL_API_KEY
# - the Tinfoil proxy already running on :9099 (run.sh starts it)
# - curl, jq

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$REPO_ROOT"

if [ -f .env ]; then
  set -a
  # shellcheck disable=SC1091
  source .env
  set +a
fi
: "${TINFOIL_API_KEY:?TINFOIL_API_KEY must be set (put it in .env at the repo root)}"

if ! command -v jq >/dev/null 2>&1; then
  echo "error: jq is required (brew install jq)"
  exit 1
fi

if ! lsof -i :9099 >/dev/null 2>&1; then
  echo "error: Tinfoil proxy is not running on :9099 — start it with ./run.sh or scripts/tinfoil-proxy.sh"
  exit 1
fi

PDF_DIR="documents-from-user/pdfs"
OUT_DIR="documents-from-user/pdfs-converted"
MODE="${DOCLING_MODE:-text}"   # text | vision | images | raw | vlm
ENDPOINT="http://localhost:9099/v1/convert/file?mode=${MODE}"

mkdir -p "$OUT_DIR"

shopt -s nullglob
PDFS=("$PDF_DIR"/*.pdf "$PDF_DIR"/*.PDF)
shopt -u nullglob

if [ ${#PDFS[@]} -eq 0 ]; then
  echo "no PDFs found in $PDF_DIR — nothing to convert"
  exit 0
fi

converted=0
skipped=0
failed=0

for pdf in "${PDFS[@]}"; do
  base="$(basename "$pdf")"
  stem="${base%.*}"
  out="$OUT_DIR/${stem}.md"

  if [ -f "$out" ]; then
    skipped=$((skipped + 1))
    continue
  fi

  echo "converting: $base"
  tmp="$(mktemp)"
  http_code=$(curl -sS -o "$tmp" -w "%{http_code}" \
    -X POST "$ENDPOINT" \
    -H "Authorization: Bearer ${TINFOIL_API_KEY}" \
    -F "files=@${pdf}") || true

  if [ "$http_code" != "200" ]; then
    echo "  failed (HTTP $http_code): $(head -c 500 "$tmp")"
    rm -f "$tmp"
    failed=$((failed + 1))
    continue
  fi

  md=$(jq -r '
    if .document.md_content then .document.md_content
    elif (.documents | type) == "array" and (.documents | length) > 0 and .documents[0].md_content then .documents[0].md_content
    else empty end
  ' < "$tmp")

  if [ -z "$md" ]; then
    echo "  failed: response had no md_content"
    echo "  body: $(head -c 500 "$tmp")"
    rm -f "$tmp"
    failed=$((failed + 1))
    continue
  fi

  printf '%s\n' "$md" > "$out"
  rm -f "$tmp"
  converted=$((converted + 1))
done

echo
echo "done — converted: $converted, skipped: $skipped, failed: $failed"
[ $failed -eq 0 ]
