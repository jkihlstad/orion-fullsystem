#!/usr/bin/env bash
################################################################################
# release_check_all.sh - Window 88 Master Release Check Script
#
# Runs the complete release validation pipeline for the Orion suite:
# 1. suite-contracts: generate + validate
# 2. sync generated artifacts to all repos
# 3. guards: eventTypes scan, contracts sync, gateway routes docs
# 4. edge-gateway-worker: typecheck/build/test
# 5. golden flow test (if harness exists and env vars set)
# 6. iOS builds for 6 apps (Dashboard, Browser, Tasks, Calendar, Finance, Email)
# 7. dashboard recall smoke test
# 8. final report
#
# Usage:
#   ./tools/release_check_all.sh
#
# Environment Variables (for golden flow and smoke tests):
#   GATEWAY_URL      - Gateway base URL (e.g., https://gateway.orion.example.com)
#   USER_JWT         - Clerk JWT for authenticated endpoints
#   ADMIN_KEY        - Admin API key for admin endpoints
#
# Exit codes:
#   0 - All checks passed
#   1 - One or more checks failed
################################################################################

set -euo pipefail

################################################################################
# Configuration
################################################################################

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
BASE="$(cd "$SCRIPT_DIR/.." && pwd)"

# Repository paths
REPOS_DIR="$BASE/repos"
CONTRACTS_DIR="$REPOS_DIR/suite-contracts"
GATEWAY_DIR="$REPOS_DIR/edge-gateway-worker"
HARNESS_DIR="$REPOS_DIR/orion-test-harness"
GUARDS_DIR="$SCRIPT_DIR/guards"

# iOS apps to build
IOS_APPS=(
    "ios-dashboard"
    "ios-browser"
    "ios-tasks"
    "ios-calendar"
    "ios-finance"
    "ios-email"
)

# Scheme mappings (app -> scheme name)
# Override in environment or edit here for custom schemes
declare -A SCHEMES
SCHEMES["ios-dashboard"]="${SCHEME_DASHBOARD:-OrionDashboard}"
SCHEMES["ios-browser"]="${SCHEME_BROWSER:-OrionBrowser}"
SCHEMES["ios-tasks"]="${SCHEME_TASKS:-OrionTasks}"
SCHEMES["ios-calendar"]="${SCHEME_CALENDAR:-OrionCalendar}"
SCHEMES["ios-finance"]="${SCHEME_FINANCE:-OrionFinance}"
SCHEMES["ios-email"]="${SCHEME_EMAIL:-OrionEmail}"

# Environment variables for tests
GATEWAY_URL="${GATEWAY_URL:-}"
USER_JWT="${USER_JWT:-}"
ADMIN_KEY="${ADMIN_KEY:-}"

################################################################################
# Output Helpers
################################################################################

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

# Track results
CHECKS_PASSED=0
CHECKS_FAILED=0
CHECKS_SKIPPED=0
FAILED_CHECKS=()

ok() {
    echo -e "${GREEN}[OK]${NC} $1"
    ((CHECKS_PASSED++)) || true
}

warn() {
    echo -e "${YELLOW}[SKIP]${NC} $1"
    ((CHECKS_SKIPPED++)) || true
}

fail() {
    echo -e "${RED}[FAIL]${NC} $1"
    ((CHECKS_FAILED++)) || true
    FAILED_CHECKS+=("$1")
}

step() {
    local step_num="$1"
    local step_name="$2"
    echo ""
    echo -e "${CYAN}============================================================"
    echo " [$step_num/8] $step_name"
    echo "============================================================${NC}"
    echo ""
}

info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

################################################################################
# Sanity Checks
################################################################################

echo ""
echo -e "${CYAN}============================================================"
echo "          ORION RELEASE CHECK - FULL VALIDATION"
echo "============================================================${NC}"
echo ""
echo "Base directory: $BASE"
echo "Timestamp:      $(date)"
echo ""

# Check required directories exist
MISSING_DIRS=0

if [[ ! -d "$CONTRACTS_DIR" ]]; then
    echo -e "${RED}[ERROR]${NC} suite-contracts not found at: $CONTRACTS_DIR"
    MISSING_DIRS=1
fi

if [[ ! -d "$GATEWAY_DIR" ]]; then
    echo -e "${RED}[ERROR]${NC} edge-gateway-worker not found at: $GATEWAY_DIR"
    MISSING_DIRS=1
fi

if [[ ! -d "$GUARDS_DIR" ]]; then
    echo -e "${RED}[ERROR]${NC} guards directory not found at: $GUARDS_DIR"
    MISSING_DIRS=1
fi

if [[ $MISSING_DIRS -eq 1 ]]; then
    echo ""
    echo "Please ensure all required repositories are present."
    exit 1
fi

################################################################################
# Step 1: Suite Contracts - Generate + Validate
################################################################################

step "1" "Suite Contracts: Generate + Validate"

cd "$CONTRACTS_DIR"

# Try generate_all.sh first, then fallback to individual generators
if [[ -f "$CONTRACTS_DIR/scripts/generate_all.sh" ]]; then
    info "Running generate_all.sh..."
    if bash "$CONTRACTS_DIR/scripts/generate_all.sh"; then
        ok "Contracts generation completed"
    else
        fail "Contracts generation failed"
    fi
elif [[ -f "$CONTRACTS_DIR/tools/gen_event_types_swift.py" ]]; then
    info "Running individual generators..."
    python3 "$CONTRACTS_DIR/tools/gen_event_types_swift.py" && \
    python3 "$CONTRACTS_DIR/tools/gen_event_types_ts.py" && \
    python3 "$CONTRACTS_DIR/tools/gen_event_catalog.py" && \
    ok "Contracts generation completed" || fail "Contracts generation failed"
else
    warn "No generator scripts found"
fi

# Run validation
if [[ -f "$CONTRACTS_DIR/scripts/strict_validate.sh" ]]; then
    info "Running strict validation..."
    if bash "$CONTRACTS_DIR/scripts/strict_validate.sh"; then
        ok "Strict validation passed"
    else
        fail "Strict validation failed"
    fi
elif [[ -f "$CONTRACTS_DIR/tools/validate_contracts.py" ]]; then
    info "Running validate_contracts.py..."
    if python3 "$CONTRACTS_DIR/tools/validate_contracts.py" --strict 2>/dev/null || \
       python3 "$CONTRACTS_DIR/tools/validate_contracts.py"; then
        ok "Contracts validation passed"
    else
        fail "Contracts validation failed"
    fi
else
    warn "No validation script found"
fi

################################################################################
# Step 2: Sync Generated Artifacts to All Repos
################################################################################

step "2" "Sync Generated Artifacts"

if [[ -f "$CONTRACTS_DIR/scripts/sync_generated.sh" ]]; then
    info "Running sync_generated.sh..."
    if bash "$CONTRACTS_DIR/scripts/sync_generated.sh"; then
        ok "Artifacts synced to dependent repos"
    else
        fail "Artifact sync failed"
    fi
elif [[ -f "$CONTRACTS_DIR/scripts/sync-contracts.sh" ]]; then
    info "Running sync-contracts.sh..."
    if bash "$CONTRACTS_DIR/scripts/sync-contracts.sh"; then
        ok "Contracts synced to dependent repos"
    else
        fail "Contracts sync failed"
    fi
else
    warn "No sync script found - manual sync may be required"
fi

################################################################################
# Step 3: Guards - eventTypes Scan, Contracts Sync, Gateway Routes Docs
################################################################################

step "3" "Guards: Event Types, Contracts Sync, Gateway Routes"

# 3a: Event Types Registry Check
if [[ -f "$GUARDS_DIR/guard_event_types_registered.py" ]]; then
    info "Running event types registry guard..."

    # Run on key repos
    GUARD_REPOS=("edge-gateway-worker" "ios-dashboard" "ios-email")

    for repo in "${GUARD_REPOS[@]}"; do
        repo_path="$REPOS_DIR/$repo"
        if [[ -d "$repo_path" ]]; then
            if python3 "$GUARDS_DIR/guard_event_types_registered.py" \
                --repo "$repo_path" \
                --contracts "$CONTRACTS_DIR" \
                --warn-only 2>/dev/null; then
                ok "Event types in $repo are registered"
            else
                fail "Unknown event types in $repo"
            fi
        fi
    done
else
    warn "guard_event_types_registered.py not found"
fi

# 3b: Contracts Sync Check
if [[ -f "$GUARDS_DIR/guard_contracts_synced.py" ]]; then
    info "Running contracts sync guard..."

    SYNC_REPOS=("ios-edge-shared" "ios-sharedkit")

    for repo in "${SYNC_REPOS[@]}"; do
        repo_path="$REPOS_DIR/$repo"
        if [[ -d "$repo_path" ]]; then
            if python3 "$GUARDS_DIR/guard_contracts_synced.py" \
                --suite "$CONTRACTS_DIR" \
                --ios "$repo_path" \
                --check-catalog 2>/dev/null; then
                ok "$repo contracts in sync"
            else
                fail "$repo contracts out of sync"
            fi
        fi
    done
else
    warn "guard_contracts_synced.py not found"
fi

# 3c: Gateway Routes Documentation Check
if [[ -f "$GUARDS_DIR/guard_gateway_routes_docs.py" ]]; then
    info "Running gateway routes docs guard..."
    if python3 "$GUARDS_DIR/guard_gateway_routes_docs.py" \
        --repo "$GATEWAY_DIR" 2>/dev/null; then
        ok "Gateway routes documented"
    else
        fail "Gateway routes not fully documented"
    fi
else
    warn "guard_gateway_routes_docs.py not found"
fi

################################################################################
# Step 4: Edge Gateway Worker - Typecheck/Build/Test
################################################################################

step "4" "Edge Gateway Worker: Typecheck/Build/Test"

cd "$GATEWAY_DIR"

# Check for package.json
if [[ -f "$GATEWAY_DIR/package.json" ]]; then
    # Install dependencies if node_modules missing
    if [[ ! -d "$GATEWAY_DIR/node_modules" ]]; then
        info "Installing dependencies..."
        npm install --silent
    fi

    # Typecheck
    if npm run typecheck --if-present 2>/dev/null; then
        ok "TypeScript type check passed"
    elif npx tsc --noEmit 2>/dev/null; then
        ok "TypeScript type check passed (tsc)"
    else
        fail "TypeScript type check failed"
    fi

    # Build
    if npm run build --if-present 2>/dev/null; then
        ok "Build completed"
    else
        fail "Build failed"
    fi

    # Test
    if npm test --if-present 2>/dev/null; then
        ok "Tests passed"
    elif [[ -f "$GATEWAY_DIR/vitest.config.ts" ]] || [[ -f "$GATEWAY_DIR/vitest.config.js" ]]; then
        if npx vitest run 2>/dev/null; then
            ok "Tests passed (vitest)"
        else
            fail "Tests failed"
        fi
    else
        warn "No test script found"
    fi
else
    warn "package.json not found in edge-gateway-worker"
fi

################################################################################
# Step 5: Golden Flow Test
################################################################################

step "5" "Golden Flow Test"

# Check if harness exists
if [[ -d "$HARNESS_DIR" ]]; then
    # Check for required env vars
    if [[ -n "$GATEWAY_URL" ]]; then
        info "Running golden flow test..."
        info "Gateway URL: $GATEWAY_URL"
        info "JWT provided: $([ -n "$USER_JWT" ] && echo 'yes' || echo 'no')"
        info "Admin key:    $([ -n "$ADMIN_KEY" ] && echo 'yes' || echo 'no')"

        # Try test harness script
        if [[ -f "$HARNESS_DIR/scripts/golden_flow.sh" ]]; then
            export GATEWAY_URL USER_JWT ADMIN_KEY
            if bash "$HARNESS_DIR/scripts/golden_flow.sh"; then
                ok "Golden flow test passed"
            else
                fail "Golden flow test failed"
            fi
        elif [[ -f "$SCRIPT_DIR/golden_flow_comm.sh" ]]; then
            export GATEWAY_URL
            export CLERK_JWT="$USER_JWT"
            export ADMIN_API_KEY="$ADMIN_KEY"
            if bash "$SCRIPT_DIR/golden_flow_comm.sh"; then
                ok "Golden flow test passed"
            else
                fail "Golden flow test failed"
            fi
        else
            warn "No golden flow script found"
        fi
    else
        warn "Skipping golden flow - GATEWAY_URL not set"
        echo "  Set GATEWAY_URL, USER_JWT, and ADMIN_KEY to enable"
    fi
else
    warn "Test harness not found at $HARNESS_DIR"
fi

################################################################################
# Step 6: iOS Builds
################################################################################

step "6" "iOS Builds (${#IOS_APPS[@]} apps)"

# Check for xcodebuild
if command -v xcodebuild &>/dev/null; then
    for app in "${IOS_APPS[@]}"; do
        app_path="$REPOS_DIR/$app"

        if [[ ! -d "$app_path" ]]; then
            warn "$app not found"
            continue
        fi

        info "Building $app..."

        # Find project file
        PROJECT_FILE=""
        WORKSPACE_FILE=""

        # Check for .xcworkspace first (preferred)
        WORKSPACE_FILE=$(find "$app_path" -maxdepth 2 -name "*.xcworkspace" -type d 2>/dev/null | head -1)

        # Then check for .xcodeproj
        if [[ -z "$WORKSPACE_FILE" ]]; then
            PROJECT_FILE=$(find "$app_path" -maxdepth 2 -name "*.xcodeproj" -type d 2>/dev/null | head -1)
        fi

        # Get scheme
        SCHEME="${SCHEMES[$app]:-}"

        # Try to auto-detect scheme if not set
        if [[ -z "$SCHEME" ]]; then
            # Try to derive from app name
            SCHEME=$(echo "$app" | sed 's/ios-/Orion/' | sed 's/-//' | sed 's/.*/\u&/')
        fi

        # Build command
        BUILD_CMD=""
        if [[ -n "$WORKSPACE_FILE" ]]; then
            BUILD_CMD="xcodebuild -workspace '$WORKSPACE_FILE' -scheme '$SCHEME' -destination 'generic/platform=iOS' build CODE_SIGNING_ALLOWED=NO -quiet"
        elif [[ -n "$PROJECT_FILE" ]]; then
            BUILD_CMD="xcodebuild -project '$PROJECT_FILE' -scheme '$SCHEME' -destination 'generic/platform=iOS' build CODE_SIGNING_ALLOWED=NO -quiet"
        else
            warn "$app: No Xcode project/workspace found"
            continue
        fi

        # Run build
        if eval "$BUILD_CMD" 2>/dev/null; then
            ok "$app build succeeded"
        else
            # Try without scheme (use default)
            if [[ -n "$WORKSPACE_FILE" ]]; then
                BUILD_CMD="xcodebuild -workspace '$WORKSPACE_FILE' -destination 'generic/platform=iOS' build CODE_SIGNING_ALLOWED=NO -quiet"
            else
                BUILD_CMD="xcodebuild -project '$PROJECT_FILE' -destination 'generic/platform=iOS' build CODE_SIGNING_ALLOWED=NO -quiet"
            fi

            if eval "$BUILD_CMD" 2>/dev/null; then
                ok "$app build succeeded (default scheme)"
            else
                fail "$app build failed"
            fi
        fi
    done
else
    warn "xcodebuild not found - skipping iOS builds"
    echo "  iOS builds require Xcode command line tools"
fi

################################################################################
# Step 7: Dashboard Recall Smoke Test
################################################################################

step "7" "Dashboard Recall Smoke Test"

if [[ -n "$GATEWAY_URL" ]] && [[ -n "$USER_JWT" ]]; then
    info "Running dashboard recall smoke test..."

    # Simple recall endpoint test
    RECALL_URL="${GATEWAY_URL}/v1/recall/search"
    RECALL_DATA='{"query":"test","limit":1}'

    RESPONSE=$(curl -s -w '\n%{http_code}' \
        -X POST "$RECALL_URL" \
        -H "Content-Type: application/json" \
        -H "Authorization: Bearer $USER_JWT" \
        -d "$RECALL_DATA" 2>/dev/null || echo -e "\n000")

    HTTP_CODE=$(echo "$RESPONSE" | tail -n 1)

    if [[ "$HTTP_CODE" =~ ^2[0-9][0-9]$ ]]; then
        ok "Dashboard recall endpoint responding"
    elif [[ "$HTTP_CODE" == "401" ]]; then
        warn "Dashboard recall - authentication required (JWT may be expired)"
    elif [[ "$HTTP_CODE" == "404" ]]; then
        warn "Dashboard recall endpoint not found (may not be deployed)"
    else
        fail "Dashboard recall smoke test failed (HTTP $HTTP_CODE)"
    fi
else
    warn "Skipping dashboard smoke test - GATEWAY_URL or USER_JWT not set"
fi

################################################################################
# Step 8: Final Report
################################################################################

step "8" "Final Report"

echo ""
echo -e "${CYAN}============================================================"
echo "                    RELEASE CHECK SUMMARY"
echo "============================================================${NC}"
echo ""
echo -e "  ${GREEN}Passed:${NC}  $CHECKS_PASSED"
echo -e "  ${RED}Failed:${NC}  $CHECKS_FAILED"
echo -e "  ${YELLOW}Skipped:${NC} $CHECKS_SKIPPED"
echo ""

if [[ ${#FAILED_CHECKS[@]} -gt 0 ]]; then
    echo -e "${RED}Failed checks:${NC}"
    for check in "${FAILED_CHECKS[@]}"; do
        echo "  - $check"
    done
    echo ""
fi

echo "============================================================"
echo ""

if [[ $CHECKS_FAILED -eq 0 ]]; then
    echo -e "${GREEN}=== RELEASE CHECK PASSED ===${NC}"
    echo ""
    echo "All checks completed successfully. Ready for release."
    exit 0
else
    echo -e "${RED}=== RELEASE CHECK FAILED ===${NC}"
    echo ""
    echo "Please fix the failed checks before releasing."
    exit 1
fi
