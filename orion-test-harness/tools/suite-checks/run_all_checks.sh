#!/bin/bash
# Run All Suite-Level Checks
# Executes ST-1, ST-2, ST-3 and generates summary report

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLS_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
MAGENTA='\033[0;35m'
NC='\033[0m'

# State directory
SUITE_STATE_DIR="/tmp/orion_suite"
mkdir -p "$SUITE_STATE_DIR"

# ============================================================================
# Parse Arguments
# ============================================================================

VERBOSE=false
SKIP_CHECKS=""
ONLY_CHECKS=""

while [[ $# -gt 0 ]]; do
    case $1 in
        --verbose|-v)
            VERBOSE=true
            shift
            ;;
        --skip)
            SKIP_CHECKS="$2"
            shift 2
            ;;
        --only)
            ONLY_CHECKS="$2"
            shift 2
            ;;
        --help|-h)
            echo "Orion Suite-Level Checks Runner"
            echo ""
            echo "Usage: $0 [options]"
            echo ""
            echo "Options:"
            echo "  --verbose, -v      Show detailed output"
            echo "  --skip CHECKS      Comma-separated list of checks to skip (registry,consent,cross-app)"
            echo "  --only CHECKS      Comma-separated list of checks to run"
            echo "  --help, -h         Show this help"
            echo ""
            echo "Checks:"
            echo "  registry    ST-1: EventType Registry Alignment"
            echo "  consent     ST-2: Consent Enforcement"
            echo "  cross-app   ST-3: Cross-App Integration"
            echo ""
            echo "Examples:"
            echo "  $0                           # Run all checks"
            echo "  $0 --skip consent            # Skip consent checks"
            echo "  $0 --only registry,consent   # Only run registry and consent"
            exit 0
            ;;
        *)
            echo -e "${RED}Unknown option: $1${NC}"
            exit 1
            ;;
    esac
done

# ============================================================================
# Helper Functions
# ============================================================================

print_banner() {
    echo ""
    echo -e "${MAGENTA}======================================================================${NC}"
    echo -e "${MAGENTA}                                                                      ${NC}"
    echo -e "${MAGENTA}            ORION SUITE-LEVEL CHECKS                                  ${NC}"
    echo -e "${MAGENTA}                                                                      ${NC}"
    echo -e "${MAGENTA}======================================================================${NC}"
    echo ""
    echo -e "${BLUE}Started:${NC} $(date)"
    echo ""
}

should_run_check() {
    local check_name="$1"

    # If --only is set, only run those checks
    if [[ -n "$ONLY_CHECKS" ]]; then
        if [[ "$ONLY_CHECKS" == *"$check_name"* ]]; then
            return 0
        else
            return 1
        fi
    fi

    # If --skip is set, skip those checks
    if [[ -n "$SKIP_CHECKS" ]]; then
        if [[ "$SKIP_CHECKS" == *"$check_name"* ]]; then
            return 1
        fi
    fi

    return 0
}

# ============================================================================
# Main Execution
# ============================================================================

print_banner

# Track results
REGISTRY_RESULT="skipped"
CONSENT_RESULT="skipped"
CROSS_APP_RESULT="skipped"

CHECKS_PASSED=0
CHECKS_FAILED=0
CHECKS_SKIPPED=0

# Initialize summary report
SUMMARY_FILE="$SUITE_STATE_DIR/summary_report.txt"
{
    echo "Orion Suite-Level Checks Summary"
    echo "================================="
    echo "Run Date: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
    echo ""
} > "$SUMMARY_FILE"

# ============================================================================
# ST-1: Registry Check
# ============================================================================

echo -e "${CYAN}----------------------------------------------------------------------${NC}"
echo -e "${CYAN}  ST-1: EventType Registry Alignment${NC}"
echo -e "${CYAN}----------------------------------------------------------------------${NC}"

if should_run_check "registry"; then
    VERBOSE_FLAG=""
    [[ "$VERBOSE" == "true" ]] && VERBOSE_FLAG="--verbose"

    set +e
    "$SCRIPT_DIR/check_registry.sh" $VERBOSE_FLAG
    registry_exit=$?
    set -e

    if [[ $registry_exit -eq 0 ]]; then
        REGISTRY_RESULT="passed"
        ((CHECKS_PASSED++))
    else
        REGISTRY_RESULT="failed"
        ((CHECKS_FAILED++))
    fi
else
    echo -e "${YELLOW}[SKIP]${NC} Registry check skipped"
    ((CHECKS_SKIPPED++))
fi

echo ""

# ============================================================================
# ST-2: Consent Check
# ============================================================================

echo -e "${CYAN}----------------------------------------------------------------------${NC}"
echo -e "${CYAN}  ST-2: Consent Enforcement${NC}"
echo -e "${CYAN}----------------------------------------------------------------------${NC}"

if should_run_check "consent"; then
    VERBOSE_FLAG=""
    [[ "$VERBOSE" == "true" ]] && VERBOSE_FLAG="--verbose"

    set +e
    "$SCRIPT_DIR/check_consent.sh" $VERBOSE_FLAG
    consent_exit=$?
    set -e

    if [[ $consent_exit -eq 0 ]]; then
        CONSENT_RESULT="passed"
        ((CHECKS_PASSED++))
    else
        CONSENT_RESULT="failed"
        ((CHECKS_FAILED++))
    fi
else
    echo -e "${YELLOW}[SKIP]${NC} Consent check skipped"
    ((CHECKS_SKIPPED++))
fi

echo ""

# ============================================================================
# ST-3: Cross-App Check
# ============================================================================

echo -e "${CYAN}----------------------------------------------------------------------${NC}"
echo -e "${CYAN}  ST-3: Cross-App Integration${NC}"
echo -e "${CYAN}----------------------------------------------------------------------${NC}"

if should_run_check "cross-app"; then
    VERBOSE_FLAG=""
    [[ "$VERBOSE" == "true" ]] && VERBOSE_FLAG="--verbose"

    set +e
    "$SCRIPT_DIR/check_cross_app.sh" $VERBOSE_FLAG
    crossapp_exit=$?
    set -e

    if [[ $crossapp_exit -eq 0 ]]; then
        CROSS_APP_RESULT="passed"
        ((CHECKS_PASSED++))
    else
        CROSS_APP_RESULT="failed"
        ((CHECKS_FAILED++))
    fi
else
    echo -e "${YELLOW}[SKIP]${NC} Cross-app check skipped"
    ((CHECKS_SKIPPED++))
fi

echo ""

# ============================================================================
# Generate Summary Report
# ============================================================================

{
    echo "Check Results:"
    echo "--------------"
    echo "ST-1 Registry Alignment:  $REGISTRY_RESULT"
    echo "ST-2 Consent Enforcement: $CONSENT_RESULT"
    echo "ST-3 Cross-App Integration: $CROSS_APP_RESULT"
    echo ""
    echo "Summary:"
    echo "  Passed:  $CHECKS_PASSED"
    echo "  Failed:  $CHECKS_FAILED"
    echo "  Skipped: $CHECKS_SKIPPED"
    echo ""

    TOTAL=$((CHECKS_PASSED + CHECKS_FAILED))
    if [[ $TOTAL -gt 0 ]]; then
        PASS_RATE=$((100 * CHECKS_PASSED / TOTAL))
        echo "  Pass Rate: ${PASS_RATE}%"
        echo ""
    fi

    echo "Individual Reports:"
    echo "  - $SUITE_STATE_DIR/registry_report.txt"
    echo "  - $SUITE_STATE_DIR/consent_report.txt"
    echo "  - $SUITE_STATE_DIR/cross_app_report.txt"
    echo ""
    echo "Completed: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} >> "$SUMMARY_FILE"

# ============================================================================
# Final Summary
# ============================================================================

echo -e "${MAGENTA}======================================================================${NC}"
echo -e "${MAGENTA}                    SUITE CHECKS SUMMARY                              ${NC}"
echo -e "${MAGENTA}======================================================================${NC}"
echo ""
echo "  Check Results:"
echo ""

# ST-1
if [[ "$REGISTRY_RESULT" == "passed" ]]; then
    echo -e "    ST-1 Registry Alignment:     ${GREEN}PASSED${NC}"
elif [[ "$REGISTRY_RESULT" == "failed" ]]; then
    echo -e "    ST-1 Registry Alignment:     ${RED}FAILED${NC}"
else
    echo -e "    ST-1 Registry Alignment:     ${YELLOW}SKIPPED${NC}"
fi

# ST-2
if [[ "$CONSENT_RESULT" == "passed" ]]; then
    echo -e "    ST-2 Consent Enforcement:    ${GREEN}PASSED${NC}"
elif [[ "$CONSENT_RESULT" == "failed" ]]; then
    echo -e "    ST-2 Consent Enforcement:    ${RED}FAILED${NC}"
else
    echo -e "    ST-2 Consent Enforcement:    ${YELLOW}SKIPPED${NC}"
fi

# ST-3
if [[ "$CROSS_APP_RESULT" == "passed" ]]; then
    echo -e "    ST-3 Cross-App Integration:  ${GREEN}PASSED${NC}"
elif [[ "$CROSS_APP_RESULT" == "failed" ]]; then
    echo -e "    ST-3 Cross-App Integration:  ${RED}FAILED${NC}"
else
    echo -e "    ST-3 Cross-App Integration:  ${YELLOW}SKIPPED${NC}"
fi

echo ""
echo "  Totals:"
echo "    Passed:  $CHECKS_PASSED"
echo "    Failed:  $CHECKS_FAILED"
echo "    Skipped: $CHECKS_SKIPPED"
echo ""

TOTAL=$((CHECKS_PASSED + CHECKS_FAILED))
if [[ $TOTAL -gt 0 ]]; then
    PASS_RATE=$((100 * CHECKS_PASSED / TOTAL))
    echo "  Pass Rate: ${PASS_RATE}%"
    echo ""
fi

echo -e "${BLUE}  Summary report: $SUMMARY_FILE${NC}"
echo ""

if [[ $CHECKS_FAILED -eq 0 && $CHECKS_PASSED -gt 0 ]]; then
    echo -e "${GREEN}======================================================================${NC}"
    echo -e "${GREEN}                    ALL SUITE CHECKS PASSED!                         ${NC}"
    echo -e "${GREEN}======================================================================${NC}"
    exit 0
elif [[ $CHECKS_FAILED -gt 0 ]]; then
    echo -e "${RED}======================================================================${NC}"
    echo -e "${RED}                    SOME SUITE CHECKS FAILED                          ${NC}"
    echo -e "${RED}======================================================================${NC}"
    exit 1
else
    echo -e "${YELLOW}======================================================================${NC}"
    echo -e "${YELLOW}                    ALL CHECKS SKIPPED                               ${NC}"
    echo -e "${YELLOW}======================================================================${NC}"
    exit 0
fi
