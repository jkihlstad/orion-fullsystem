#!/usr/bin/env bash
set -euo pipefail

ROOT="${1:-/Users/tonyakihlstadius/Documents/Orion/Orion Codebase RAG/repos}"
SHARED_DIR="$(cd "$(dirname "$0")/.." && pwd)/Shared"

echo "========================================"
echo "  Orion iOS Shared Code Sync"
echo "========================================"
echo "Source: $SHARED_DIR"
echo "Target: $ROOT/ios-*"
echo ""

SYNCED=0
SKIPPED=0

# Helper to capitalize first letter
capitalize() {
    echo "$1" | sed 's/.*/\u&/'
}

for repo in "$ROOT"/ios-*; do
  [[ -d "$repo" ]] || continue

  APP_NAME=$(basename "$repo" | sed 's/ios-//')
  APP_CAP=$(echo "$APP_NAME" | awk '{print toupper(substr($0,1,1)) tolower(substr($0,2))}')

  # Find the iOS source directory (varies by repo structure)
  DEST=""

  # Check various possible structures
  if [[ -d "$repo/ios" ]]; then
    # ios-browser style: ios/OrionBrowser/
    DEST="$repo/ios/OrionShared"
  elif [[ -d "$repo/${APP_CAP}App" ]]; then
    # ios-tasks style: TasksApp/
    DEST="$repo/${APP_CAP}App/OrionShared"
  elif [[ -d "$repo/Orion${APP_CAP}" ]]; then
    # ios-communication style: OrionCommunication/
    DEST="$repo/Orion${APP_CAP}/OrionShared"
  elif [[ -d "$repo/EmailApp" ]]; then
    # Special case for email
    DEST="$repo/EmailApp/OrionShared"
  elif [[ -d "$repo/FinanceApp" ]]; then
    # Special case for finance
    DEST="$repo/FinanceApp/OrionShared"
  elif [[ -d "$repo/App" ]]; then
    # ios-dashboard style: App/ at root
    DEST="$repo/OrionShared"
  else
    # Check if there are any Swift files at root (like dashboard)
    if ls "$repo"/*.swift 1>/dev/null 2>&1; then
      DEST="$repo/OrionShared"
    else
      echo "⚠️  SKIP: $(basename "$repo") - could not find iOS source directory"
      ((SKIPPED++)) || true
      continue
    fi
  fi

  mkdir -p "$DEST"
  rsync -a --delete "$SHARED_DIR/" "$DEST/"
  echo "✅ $(basename "$repo") -> $DEST"
  ((SYNCED++)) || true
done

echo ""
echo "========================================"
echo "  Sync Complete"
echo "========================================"
echo "Synced: $SYNCED repos"
echo "Skipped: $SKIPPED repos"
