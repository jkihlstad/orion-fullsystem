#!/usr/bin/env bash
set -euo pipefail

ROOT="${1:-/Users/tonyakihlstadius/Documents/Orion/Orion Codebase RAG/repos}"

echo "========================================"
echo "  Orion iOS Repo Configuration Verifier"
echo "========================================"
echo "Scanning: $ROOT/ios-*"
echo ""

PASS=0
WARN=0
FAIL=0

check_keychain_group() {
  local repo="$1"
  local found=0

  # Search for entitlements files
  while IFS= read -r -d '' entitlements; do
    if grep -q "keychain-access-groups" "$entitlements" 2>/dev/null; then
      if grep -q "com.orion" "$entitlements" 2>/dev/null; then
        found=1
        break
      fi
    fi
  done < <(find "$repo" -name "*.entitlements" -print0 2>/dev/null)

  echo $found
}

check_clerk_key() {
  local repo="$1"
  local found=0

  # Search for Info.plist files
  while IFS= read -r -d '' plist; do
    if grep -q "ORION_CLERK_PUBLISHABLE_KEY" "$plist" 2>/dev/null; then
      found=1
      break
    fi
  done < <(find "$repo" -name "Info.plist" -print0 2>/dev/null)

  echo $found
}

check_shared_directory() {
  local repo="$1"
  local found=0

  # Check for SharedKit or OrionShared directory
  if [[ -d "$repo/SharedKit" ]] || \
     [[ -d "$repo/OrionShared" ]] || \
     find "$repo" -type d -name "OrionShared" 2>/dev/null | grep -q .; then
    found=1
  fi

  echo $found
}

for repo in "$ROOT"/ios-*; do
  [[ -d "$repo" ]] || continue

  REPO_NAME=$(basename "$repo")
  echo "----------------------------------------"
  echo "Checking: $REPO_NAME"
  echo "----------------------------------------"

  REPO_ISSUES=0

  # Check 1: Keychain access group
  if [[ $(check_keychain_group "$repo") -eq 1 ]]; then
    echo "  ✅ Keychain access group: CONFIGURED"
  else
    echo "  ❌ Keychain access group: MISSING"
    echo "     -> Add 'com.orion.shared' to keychain-access-groups in entitlements"
    ((REPO_ISSUES++))
  fi

  # Check 2: ORION_CLERK_PUBLISHABLE_KEY
  if [[ $(check_clerk_key "$repo") -eq 1 ]]; then
    echo "  ✅ ORION_CLERK_PUBLISHABLE_KEY: CONFIGURED"
  else
    echo "  ❌ ORION_CLERK_PUBLISHABLE_KEY: MISSING"
    echo "     -> Add ORION_CLERK_PUBLISHABLE_KEY to Info.plist"
    ((REPO_ISSUES++))
  fi

  # Check 3: SharedKit/OrionShared directory
  if [[ $(check_shared_directory "$repo") -eq 1 ]]; then
    echo "  ✅ SharedKit/OrionShared directory: EXISTS"
  else
    echo "  ⚠️  SharedKit/OrionShared directory: MISSING"
    echo "     -> Run sync_to_ios_repos.sh to create"
    ((REPO_ISSUES++))
  fi

  echo ""

  if [[ $REPO_ISSUES -eq 0 ]]; then
    ((PASS++))
  elif [[ $REPO_ISSUES -lt 3 ]]; then
    ((WARN++))
  else
    ((FAIL++))
  fi
done

echo "========================================"
echo "  Verification Summary"
echo "========================================"
echo "✅ Fully configured: $PASS repos"
echo "⚠️  Partially configured: $WARN repos"
echo "❌ Not configured: $FAIL repos"
echo ""

if [[ $FAIL -gt 0 ]] || [[ $WARN -gt 0 ]]; then
  echo "Run 'new_app_checklist.sh <app-name>' for setup instructions."
  exit 1
fi

echo "All repositories are properly configured!"
exit 0
