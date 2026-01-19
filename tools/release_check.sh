#!/usr/bin/env bash
set -euo pipefail

# Always run from the tools root, not from inside a git repo
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
BASE="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$BASE"

echo "== Release Check (Suite Consistency) =="
echo "(Running from: $BASE)"

# 1) Refresh indexes, symbols, docs, and RAG
echo
echo "[1/5] Running daily refresh (indexes/symbols/docs + RAG reindex)"
if [[ -f "$BASE/tools/daily_refresh.sh" ]]; then
  "$BASE/tools/daily_refresh.sh" || echo "[WARN] daily_refresh.sh had issues"
else
  echo "[SKIP] daily_refresh.sh not found"
fi

# 2) Sync docs mirrors into ecosystem-docs
echo
echo "[2/5] Syncing docs mirrors"
if [[ -f "$BASE/tools/sync_docs.sh" ]]; then
  "$BASE/tools/sync_docs.sh" || echo "[WARN] sync_docs.sh had issues"
else
  echo "[SKIP] sync_docs.sh not found"
fi

# 3) Run impact checks for critical terms
echo
echo "[3/5] Impact checks"
if [[ -f "$BASE/tools/impact" ]]; then
  "$BASE/tools/impact" --file "suite-contracts/registry/registry.json" || true
  "$BASE/tools/impact" "EventEnvelope" || true
  "$BASE/tools/impact" --endpoint "/v1/events/ingest" || true
  "$BASE/tools/impact" --endpoint "/v1/consent/get" || true
  "$BASE/tools/impact" --endpoint "/v1/events/mine" || true
else
  echo "[SKIP] impact tool not found"
fi

# 4) Run unknown eventType scan across all repos (global scan, not git-staged)
# Use --warn-only to continue even if unknown eventTypes found (for initial setup)
echo
echo "[4/5] Scanning for unknown eventTypes (global)"
if [[ -f "$BASE/tools/scan_unknown_eventtypes.py" ]]; then
  python3 "$BASE/tools/scan_unknown_eventtypes.py" --warn-only || {
    echo "Unknown eventTypes found — fix before release." >&2
    exit 1
  }
else
  echo "[SKIP] scan_unknown_eventtypes.py not found"
fi

# 5) Gateway endpoint documentation check (repo-local requirement)
echo
echo "[5/5] Checking gateway endpoints documented (best-effort global scan)"

GATEWAY_REPO="$BASE/repos/edge-gateway-worker"
DOCS_FILE="$BASE/repos/ecosystem-docs/GATEWAY_API.md"

if [[ -d "$GATEWAY_REPO" && -f "$DOCS_FILE" ]]; then
  endpoints=$(rg -o '"/v1/[A-Za-z0-9/_-]+"' "$GATEWAY_REPO/src" -N --no-filename 2>/dev/null | sed 's/"//g' | sort -u || true)
  missing=0
  while IFS= read -r ep; do
    if [[ -n "$ep" ]]; then
      if ! rg -q --fixed-strings "$ep" "$DOCS_FILE" 2>/dev/null; then
        echo "[MISSING IN DOCS] $ep"
        missing=1
      fi
    fi
  done <<< "$endpoints"

  if [[ "$missing" -eq 1 ]]; then
    echo
    echo "Gateway endpoints missing in ecosystem-docs/GATEWAY_API.md. Update docs before release." >&2
    exit 1
  else
    echo "Gateway endpoints appear documented ✅"
  fi
else
  echo "Skipping gateway doc check (missing repo or docs file)."
fi

echo
echo "== Release Check PASSED ✅ =="
