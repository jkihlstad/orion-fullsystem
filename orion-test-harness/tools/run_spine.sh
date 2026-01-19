#!/bin/bash
# Orion Golden Spine Test Runner
# Executes all spine tests in sequence

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SPINE_DIR="$SCRIPT_DIR/spine"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

# ============================================================================
# Check Required Tools
# ============================================================================

check_required_tools() {
    local missing=0

    echo -e "${BLUE}Checking required tools...${NC}"

    if ! command -v curl &> /dev/null; then
        echo -e "${RED}[MISSING] curl${NC}"
        ((missing++))
    else
        echo -e "${GREEN}[OK]${NC} curl"
    fi

    if ! command -v jq &> /dev/null; then
        echo -e "${RED}[MISSING] jq${NC}"
        ((missing++))
    else
        echo -e "${GREEN}[OK]${NC} jq"
    fi

    if ! command -v python3 &> /dev/null; then
        echo -e "${RED}[MISSING] python3${NC}"
        ((missing++))
    else
        echo -e "${GREEN}[OK]${NC} python3"
    fi

    if ! command -v openssl &> /dev/null; then
        echo -e "${RED}[MISSING] openssl${NC}"
        ((missing++))
    else
        echo -e "${GREEN}[OK]${NC} openssl"
    fi

    if [[ $missing -gt 0 ]]; then
        echo ""
        echo -e "${RED}Error: $missing required tool(s) missing. Please install them and try again.${NC}"
        exit 1
    fi

    echo ""
}

# ============================================================================
# Source Environment
# ============================================================================

# Source env.sh if it exists, otherwise fall back to .env or env.example
if [[ -f "$SCRIPT_DIR/env.sh" ]]; then
    source "$SCRIPT_DIR/env.sh"
elif [[ -f "$SCRIPT_DIR/.env" ]]; then
    set -a
    source "$SCRIPT_DIR/.env"
    set +a
elif [[ -f "$SCRIPT_DIR/env.example" ]]; then
    echo -e "${YELLOW}Warning: Using env.example - copy to env.sh and configure${NC}"
    set -a
    source "$SCRIPT_DIR/env.example"
    set +a
else
    echo -e "${RED}Error: No env.sh, .env, or env.example found${NC}"
    exit 1
fi

# Export all path variables
export GATEWAY_URL="${GATEWAY_URL:-https://gateway-staging.orion.app}"
export CLERK_JWT="${CLERK_JWT:-}"
export ADMIN_API_KEY="${ADMIN_API_KEY:-}"
export REQUEST_HMAC_SECRET="${REQUEST_HMAC_SECRET:-}"

export PATH_HEALTH="${PATH_HEALTH:-/health}"
export PATH_CONSENT_GET="${PATH_CONSENT_GET:-/v1/consent/get}"
export PATH_BLOBS_SIGN="${PATH_BLOBS_SIGN:-/v1/blobs/signUpload}"
export PATH_EVENTS_INGEST="${PATH_EVENTS_INGEST:-/v1/events/ingest}"
export PATH_ADMIN_DELIVERY="${PATH_ADMIN_DELIVERY:-/v1/admin/delivery/status}"
export PATH_ADMIN_RECENT="${PATH_ADMIN_RECENT:-/v1/admin/delivery/recent}"
export PATH_EVENTS_LIST="${PATH_EVENTS_LIST:-/v1/events/list}"
export PATH_BRAIN_QUERY="${PATH_BRAIN_QUERY:-/v1/brain/query}"
export DASHBOARD_EXPECT_EVENT_LOOKBACK_DAYS="${DASHBOARD_EXPECT_EVENT_LOOKBACK_DAYS:-7}"

# Source the HTTP library
source "$SCRIPT_DIR/lib/http.sh"

# ============================================================================
# Parse Arguments
# ============================================================================

SKIP_STEPS=""
ONLY_STEPS=""
VERBOSE=false
RUN_SUITE_CHECKS=false
RUN_6APP=false

while [[ $# -gt 0 ]]; do
    case $1 in
        --skip)
            SKIP_STEPS="$2"
            shift 2
            ;;
        --only)
            ONLY_STEPS="$2"
            shift 2
            ;;
        --verbose|-v)
            VERBOSE=true
            shift
            ;;
        --suite-checks)
            RUN_SUITE_CHECKS=true
            shift
            ;;
        --6app)
            RUN_6APP=true
            shift
            ;;
        --help|-h)
            echo "Orion Golden Spine Test Suite"
            echo ""
            echo "Usage: $0 [options]"
            echo ""
            echo "Options:"
            echo "  --skip STEPS       Comma-separated list of step numbers to skip"
            echo "  --only STEPS       Comma-separated list of step numbers to run"
            echo "  --verbose, -v      Show verbose output"
            echo "  --suite-checks     Also run suite-level checks (ST-1, ST-2, ST-3) after spine tests"
            echo "  --6app             Run 6-App Test Program (Dashboard, Browser, Finance, Calendar, Tasks, Email)"
            echo "  --help, -h         Show this help"
            echo ""
            echo "Examples:"
            echo "  $0                     # Run all steps"
            echo "  $0 --skip 03,04,05     # Skip event ingestion steps"
            echo "  $0 --only 00,01        # Only run health and consent"
            echo "  $0 --suite-checks      # Run spine tests + suite checks"
            echo "  $0 --6app              # Run 6-App Test Program"
            exit 0
            ;;
        *)
            echo -e "${RED}Unknown option: $1${NC}"
            exit 1
            ;;
    esac
done

# If --6app flag is set, delegate to 6-app test runner
if [[ "$RUN_6APP" == "true" ]]; then
    exec "$SCRIPT_DIR/run_6app_test.sh"
fi

# ============================================================================
# Helper Functions
# ============================================================================

# Check if step should run
should_run_step() {
    local step_num="$1"

    # If --only is set, only run those steps
    if [[ -n "$ONLY_STEPS" ]]; then
        if [[ "$ONLY_STEPS" == *"$step_num"* ]]; then
            return 0
        else
            return 1
        fi
    fi

    # If --skip is set, skip those steps
    if [[ -n "$SKIP_STEPS" ]]; then
        if [[ "$SKIP_STEPS" == *"$step_num"* ]]; then
            return 1
        fi
    fi

    return 0
}

# ============================================================================
# Main Execution
# ============================================================================

# Check for required tools
check_required_tools

# Banner
echo -e "${CYAN}"
echo "======================================================================"
echo "                                                                      "
echo "            ORION GOLDEN SPINE TEST SUITE                             "
echo "                                                                      "
echo "======================================================================"
echo -e "${NC}"

echo -e "${YELLOW}Gateway:${NC} ${GATEWAY_URL}"
echo -e "${YELLOW}Started:${NC} $(date)"
echo ""

# Initialize state directory
init_state_dir

# Track results
PASSED=0
FAILED=0
SKIPPED=0
FAILED_STEPS=""

# Run each step
for step_file in "$SPINE_DIR"/step_*.sh; do
    if [[ ! -f "$step_file" ]]; then
        continue
    fi

    # Extract step number from filename
    step_num=$(basename "$step_file" | sed 's/step_\([0-9]*\)_.*/\1/')

    if ! should_run_step "$step_num"; then
        echo -e "${YELLOW}[SKIP]${NC} Step $step_num"
        ((SKIPPED++))
        continue
    fi

    # Run the step and capture result
    set +e
    "$step_file"
    step_result=$?
    set -e

    if [[ $step_result -eq 0 ]]; then
        ((PASSED++))
    else
        ((FAILED++))
        FAILED_STEPS="${FAILED_STEPS} ${step_num}"
    fi
done

# ============================================================================
# Spine Test Summary
# ============================================================================

echo ""
echo -e "${CYAN}======================================================================${NC}"
echo -e "${CYAN}                    SPINE TEST SUMMARY                                ${NC}"
echo -e "${CYAN}======================================================================${NC}"
echo ""

echo -e "Passed:  ${GREEN}${PASSED}${NC}"
echo -e "Failed:  ${RED}${FAILED}${NC}"
echo -e "Skipped: ${YELLOW}${SKIPPED}${NC}"
echo ""

TOTAL=$((PASSED + FAILED))
if [[ $TOTAL -gt 0 ]]; then
    PASS_RATE=$((100 * PASSED / TOTAL))
    echo -e "Pass Rate: ${PASS_RATE}%"
    echo ""
fi

SPINE_FAILED=$FAILED

# ============================================================================
# Suite-Level Checks (optional)
# ============================================================================

SUITE_FAILED=0

if [[ "$RUN_SUITE_CHECKS" == "true" ]]; then
    echo ""
    echo -e "${CYAN}======================================================================${NC}"
    echo -e "${CYAN}                    RUNNING SUITE-LEVEL CHECKS                        ${NC}"
    echo -e "${CYAN}======================================================================${NC}"
    echo ""

    SUITE_CHECKS_DIR="$SCRIPT_DIR/suite-checks"

    if [[ -x "$SUITE_CHECKS_DIR/run_all_checks.sh" ]]; then
        VERBOSE_FLAG=""
        [[ "$VERBOSE" == "true" ]] && VERBOSE_FLAG="--verbose"

        set +e
        "$SUITE_CHECKS_DIR/run_all_checks.sh" $VERBOSE_FLAG
        suite_exit=$?
        set -e

        if [[ $suite_exit -ne 0 ]]; then
            SUITE_FAILED=1
        fi
    else
        echo -e "${RED}[ERROR]${NC} Suite checks not found at $SUITE_CHECKS_DIR/run_all_checks.sh"
        SUITE_FAILED=1
    fi
fi

# ============================================================================
# Final Summary
# ============================================================================

echo ""
echo -e "${CYAN}======================================================================${NC}"
echo -e "${CYAN}                        FINAL SUMMARY                                 ${NC}"
echo -e "${CYAN}======================================================================${NC}"
echo ""

echo "Spine Tests:"
echo -e "  Passed:  ${GREEN}${PASSED}${NC}"
echo -e "  Failed:  ${RED}${SPINE_FAILED}${NC}"
echo -e "  Skipped: ${YELLOW}${SKIPPED}${NC}"

if [[ "$RUN_SUITE_CHECKS" == "true" ]]; then
    echo ""
    echo "Suite Checks:"
    if [[ $SUITE_FAILED -eq 0 ]]; then
        echo -e "  Status:  ${GREEN}PASSED${NC}"
    else
        echo -e "  Status:  ${RED}FAILED${NC}"
    fi
fi

echo ""

TOTAL_FAILED=$((SPINE_FAILED + SUITE_FAILED))

if [[ $TOTAL_FAILED -eq 0 ]]; then
    echo -e "${GREEN}======================================================================${NC}"
    echo -e "${GREEN}                    ALL TESTS PASSED!                                ${NC}"
    echo -e "${GREEN}======================================================================${NC}"
    exit 0
else
    echo -e "${RED}======================================================================${NC}"
    echo -e "${RED}                    SOME TESTS FAILED                                 ${NC}"
    if [[ $SPINE_FAILED -gt 0 ]]; then
        echo -e "${RED}  Failed spine steps:${FAILED_STEPS}                                  ${NC}"
    fi
    if [[ $SUITE_FAILED -gt 0 ]]; then
        echo -e "${RED}  Suite checks failed                                                ${NC}"
    fi
    echo -e "${RED}======================================================================${NC}"
    exit 1
fi
