#!/usr/bin/env bash
################################################################################
# release_check_quick.sh - Window 88 Quick Release Check Script
#
# A faster version of release_check_all.sh that skips iOS builds.
# Use for quick iteration during development.
#
# Steps:
# 1. suite-contracts: generate + validate
# 2. sync generated artifacts
# 3. guards: eventTypes, contracts sync, gateway routes
# 4. edge-gateway-worker: typecheck/build/test
# 5. golden flow test (if env vars set)
#
# Usage:
#   ./tools/release_check_quick.sh
#
# Environment Variables:
#   GATEWAY_URL      - Gateway base URL for golden flow test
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

# Environment variables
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
NC='\033[0m'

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
    echo " [$step_num/5] $step_name"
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
echo "          ORION RELEASE CHECK - QUICK MODE"
echo "          (Skips iOS builds for fast iteration)"
echo "============================================================${NC}"
echo ""
echo "Base directory: $BASE"
echo "Timestamp:      $(date)"
echo ""

# Verify required directories
if [[ ! -d "$CONTRACTS_DIR" ]]; then
    echo -e "${RED}[ERROR]${NC} suite-contracts not found: $CONTRACTS_DIR"
    exit 1
fi

if [[ ! -d "$GATEWAY_DIR" ]]; then
    echo -e "${RED}[ERROR]${NC} edge-gateway-worker not found: $GATEWAY_DIR"
    exit 1
fi

################################################################################
# Step 1: Suite Contracts - Generate + Validate
################################################################################

step "1" "Suite Contracts: Generate + Validate"

cd "$CONTRACTS_DIR"

# Generate
if [[ -f "$CONTRACTS_DIR/scripts/generate_all.sh" ]]; then
    info "Running generate_all.sh..."
    if bash "$CONTRACTS_DIR/scripts/generate_all.sh"; then
        ok "Contracts generated"
    else
        fail "Contract generation failed"
    fi
else
    warn "No generator script found"
fi

# Validate
if [[ -f "$CONTRACTS_DIR/tools/validate_contracts.py" ]]; then
    info "Running validation..."
    if python3 "$CONTRACTS_DIR/tools/validate_contracts.py" 2>/dev/null; then
        ok "Contracts validated"
    else
        fail "Contract validation failed"
    fi
else
    warn "No validation script found"
fi

################################################################################
# Step 2: Sync Generated Artifacts
################################################################################

step "2" "Sync Generated Artifacts"

if [[ -f "$CONTRACTS_DIR/scripts/sync_generated.sh" ]]; then
    info "Running sync_generated.sh..."
    if bash "$CONTRACTS_DIR/scripts/sync_generated.sh"; then
        ok "Artifacts synced"
    else
        fail "Sync failed"
    fi
elif [[ -f "$CONTRACTS_DIR/scripts/sync-contracts.sh" ]]; then
    info "Running sync-contracts.sh..."
    if bash "$CONTRACTS_DIR/scripts/sync-contracts.sh"; then
        ok "Contracts synced"
    else
        fail "Sync failed"
    fi
else
    warn "No sync script found"
fi

################################################################################
# Step 3: Guards
################################################################################

step "3" "Guards: Event Types, Contracts Sync, Gateway Routes"

# Event Types Registry
if [[ -f "$GUARDS_DIR/guard_event_types_registered.py" ]]; then
    info "Checking event types..."
    if python3 "$GUARDS_DIR/guard_event_types_registered.py" \
        --repo "$GATEWAY_DIR" \
        --contracts "$CONTRACTS_DIR" \
        --warn-only 2>/dev/null; then
        ok "Event types registered"
    else
        fail "Unknown event types found"
    fi
else
    warn "Event types guard not found"
fi

# Contracts Sync
if [[ -f "$GUARDS_DIR/guard_contracts_synced.py" ]]; then
    info "Checking contracts sync..."
    IOS_SHARED="$REPOS_DIR/ios-edge-shared"
    if [[ -d "$IOS_SHARED" ]]; then
        if python3 "$GUARDS_DIR/guard_contracts_synced.py" \
            --suite "$CONTRACTS_DIR" \
            --ios "$IOS_SHARED" 2>/dev/null; then
            ok "Contracts in sync"
        else
            fail "Contracts out of sync"
        fi
    else
        warn "ios-edge-shared not found"
    fi
else
    warn "Contracts sync guard not found"
fi

# Gateway Routes Docs
if [[ -f "$GUARDS_DIR/guard_gateway_routes_docs.py" ]]; then
    info "Checking gateway routes..."
    if python3 "$GUARDS_DIR/guard_gateway_routes_docs.py" \
        --repo "$GATEWAY_DIR" 2>/dev/null; then
        ok "Gateway routes documented"
    else
        fail "Gateway routes not documented"
    fi
else
    warn "Gateway routes guard not found"
fi

################################################################################
# Step 4: Edge Gateway Worker - Build + Test
################################################################################

step "4" "Edge Gateway Worker: Build + Test"

cd "$GATEWAY_DIR"

if [[ -f "$GATEWAY_DIR/package.json" ]]; then
    # Install if needed
    if [[ ! -d "$GATEWAY_DIR/node_modules" ]]; then
        info "Installing dependencies..."
        npm install --silent 2>/dev/null
    fi

    # Typecheck
    if npm run typecheck --if-present 2>/dev/null || npx tsc --noEmit 2>/dev/null; then
        ok "Type check passed"
    else
        fail "Type check failed"
    fi

    # Build
    if npm run build --if-present 2>/dev/null; then
        ok "Build passed"
    else
        fail "Build failed"
    fi

    # Test
    if npm test --if-present 2>/dev/null; then
        ok "Tests passed"
    else
        fail "Tests failed"
    fi
else
    warn "No package.json in gateway"
fi

################################################################################
# Step 5: Golden Flow Test
################################################################################

step "5" "Golden Flow Test"

if [[ -n "$GATEWAY_URL" ]]; then
    info "Gateway URL: $GATEWAY_URL"

    # Use golden_flow_comm.sh if available
    if [[ -f "$SCRIPT_DIR/golden_flow_comm.sh" ]]; then
        export GATEWAY_URL
        export CLERK_JWT="$USER_JWT"
        export ADMIN_API_KEY="$ADMIN_KEY"

        if bash "$SCRIPT_DIR/golden_flow_comm.sh"; then
            ok "Golden flow passed"
        else
            fail "Golden flow failed"
        fi
    elif [[ -f "$HARNESS_DIR/scripts/golden_flow.sh" ]]; then
        export GATEWAY_URL USER_JWT ADMIN_KEY
        if bash "$HARNESS_DIR/scripts/golden_flow.sh"; then
            ok "Golden flow passed"
        else
            fail "Golden flow failed"
        fi
    else
        # Simple health check fallback
        info "Running basic health check..."
        HTTP_CODE=$(curl -s -o /dev/null -w '%{http_code}' "${GATEWAY_URL}/health" 2>/dev/null || echo "000")
        if [[ "$HTTP_CODE" =~ ^2[0-9][0-9]$ ]]; then
            ok "Health check passed (HTTP $HTTP_CODE)"
        else
            fail "Health check failed (HTTP $HTTP_CODE)"
        fi
    fi
else
    warn "GATEWAY_URL not set - skipping golden flow"
    echo "  Set GATEWAY_URL to enable gateway testing"
fi

################################################################################
# Summary
################################################################################

echo ""
echo -e "${CYAN}============================================================"
echo "                    QUICK CHECK SUMMARY"
echo "============================================================${NC}"
echo ""
echo -e "  ${GREEN}Passed:${NC}  $CHECKS_PASSED"
echo -e "  ${RED}Failed:${NC}  $CHECKS_FAILED"
echo -e "  ${YELLOW}Skipped:${NC} $CHECKS_SKIPPED"
echo ""

if [[ ${#FAILED_CHECKS[@]} -gt 0 ]]; then
    echo -e "${RED}Failed:${NC}"
    for check in "${FAILED_CHECKS[@]}"; do
        echo "  - $check"
    done
    echo ""
fi

echo "============================================================"
echo ""
echo -e "${BLUE}NOTE:${NC} This quick check skipped iOS builds."
echo "      Run release_check_all.sh for full validation."
echo ""

if [[ $CHECKS_FAILED -eq 0 ]]; then
    echo -e "${GREEN}=== QUICK CHECK PASSED ===${NC}"
    exit 0
else
    echo -e "${RED}=== QUICK CHECK FAILED ===${NC}"
    exit 1
fi
