#!/usr/bin/env bash
set -euo pipefail

BASE="/Users/tonyakihlstadius/Documents/Orion/Orion Codebase RAG/repos"
DOCS="$BASE/ecosystem-docs"

if [[ ! -d "$DOCS" ]]; then
  mkdir -p "$DOCS"
  echo "Created ecosystem-docs directory at: $DOCS"
fi

echo "== Syncing repo-local docs mirrors into ecosystem-docs =="

sync_one() {
  local from_repo="$1"
  local from_file="$2"
  local to_file="$3"

  local src="$BASE/$from_repo/$from_file"
  local dst="$DOCS/$to_file"

  if [[ -f "$src" ]]; then
    mkdir -p "$(dirname "$dst")"
    cp "$src" "$dst"
    echo "[OK] $from_repo/$from_file -> ecosystem-docs/$to_file"
  else
    echo "[SKIP] missing $src"
  fi
}

# Gateway API docs
sync_one "edge-gateway-worker" "DOCS_GATEWAY_API.md" "GATEWAY_API.md"

# Contracts docs
sync_one "suite-contracts" "DOCS_CONTRACTS.md" "CONTRACTS.md"

# Backend docs
sync_one "brain-platform" "DOCS_BRAIN_API.md" "BRAIN_API.md"
sync_one "convex-ingestion-store" "DOCS_INGESTION.md" "INGESTION.md"
sync_one "social-backend" "DOCS_SOCIAL.md" "SOCIAL.md"

# Dashboard docs
sync_one "ios-dashboard" "DOCS_DASHBOARD.md" "DASHBOARD.md"

echo
echo "== Done sync =="
echo "Now commit changes inside ecosystem-docs if needed."
