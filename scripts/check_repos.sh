#!/usr/bin/env bash
set -euo pipefail

BASE="$HOME/ecosystem/repos"

REPOS=(
  ios-finance ios-browser ios-dating ios-social-networking ios-tasks ios-calendar ios-email ios-communication ios-sleep ios-workouts ios-nutrition
  ios-dashboard
  edge-gateway-worker brain-platform convex-ingestion-store social-backend suite-contracts
)

missing=0
for r in "${REPOS[@]}"; do
  if [[ ! -d "${BASE}/${r}" ]]; then
    echo "[MISSING] ${BASE}/${r}"
    missing=1
  else
    echo "[OK] ${r}"
  fi
done

if [[ $missing -eq 1 ]]; then
  echo
  echo "Some repos are missing. Fix folder names/locations, then re-run."
  exit 1
fi

echo
echo "All repos present ✅"
