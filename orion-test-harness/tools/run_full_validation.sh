#!/usr/bin/env bash
#
# Orion 6-App Full Validation Runner
# Runs all validation phases and generates a comprehensive report
#
# Usage: ./run_full_validation.sh [options]
#
# Options:
#   --skip-smoke       Skip Phase 0 smoke tests
#   --skip-brain       Skip Brain query tests
#   --app APP          Run only specific app (browser|finance|calendar|tasks|email)
#   --report-only      Generate report from last run (don't run tests)
#   --verbose          Enable verbose output
#   --help             Show this help
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPORT_FILE="/tmp/orion_validation_report.txt"
RESULTS_FILE="/tmp/orion_spine/validation_results.json"
SPINE_STATE_DIR="/tmp/orion_spine"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
MAGENTA='\033[0;35m'
NC='\033[0m'
BOLD='\033[1m'

# Options
SKIP_SMOKE=false
SKIP_BRAIN=false
SPECIFIC_APP=""
REPORT_ONLY=false
VERBOSE=false

# Results
PHASE0_PASSED=0
PHASE0_FAILED=0
PHASE1_PASSED=0
PHASE1_FAILED=0
PHASE2_PASSED=0
PHASE2_FAILED=0
TOTAL_PASSED=0
TOTAL_FAILED=0
START_TIME=""
END_TIME=""

# Parse arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        --skip-smoke) SKIP_SMOKE=true; shift ;;
        --skip-brain) SKIP_BRAIN=true; shift ;;
        --app) SPECIFIC_APP="$2"; shift 2 ;;
        --report-only) REPORT_ONLY=true; shift ;;
        --verbose) VERBOSE=true; shift ;;
        --help|-h)
            head -20 "$0" | grep -E "^#" | sed 's/^# *//'
            exit 0
            ;;
        *) echo "Unknown option: $1"; exit 1 ;;
    esac
done

# Source libraries
source "$SCRIPT_DIR/lib/http.sh" 2>/dev/null || true
load_env 2>/dev/null || true

# Initialize
mkdir -p "$SPINE_STATE_DIR"
START_TIME=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

# Logging
log() {
    local level="$1"
    local message="$2"
    local timestamp
    timestamp=$(date +"%Y-%m-%d %H:%M:%S")

    case "$level" in
        INFO)  echo -e "${BLUE}[$timestamp]${NC} $message" ;;
        PASS)  echo -e "${GREEN}[$timestamp]${NC} $message" ;;
        FAIL)  echo -e "${RED}[$timestamp]${NC} $message" ;;
        WARN)  echo -e "${YELLOW}[$timestamp]${NC} $message" ;;
        *)     echo "[$timestamp] $message" ;;
    esac

    # Also write to report file
    echo "[$timestamp] [$level] $message" >> "$REPORT_FILE"
}

# Banner
print_banner() {
    echo -e "${CYAN}"
    echo "======================================================================"
    echo "                ORION 6-APP FULL VALIDATION"
    echo "======================================================================"
    echo ""
    echo "  Dashboard  |  Browser  |  Finance  |  Calendar  |  Tasks  |  Email"
    echo ""
    echo "======================================================================"
    echo -e "${NC}"
}

# Initialize report file
init_report() {
    cat > "$REPORT_FILE" <<EOF
================================================================================
                     ORION 6-APP VALIDATION REPORT
================================================================================

Start Time: $START_TIME
Environment: ${GATEWAY_URL:-not set}
Test Run ID: 6app-$(date +%Y%m%d)-$(date +%H%M%S)

================================================================================
                              PHASE RESULTS
================================================================================

EOF
}

# Run a test script and capture results
run_test() {
    local phase="$1"
    local name="$2"
    local script="$3"

    log "INFO" "Running: $name"

    local start
    start=$(date +%s)

    local result=0
    if [[ -f "$script" ]]; then
        if $VERBOSE; then
            bash "$script" 2>&1 | tee -a "$REPORT_FILE" || result=$?
        else
            bash "$script" >> "$REPORT_FILE" 2>&1 || result=$?
        fi
    else
        log "WARN" "Script not found: $script"
        result=2
    fi

    local end
    end=$(date +%s)
    local duration=$((end - start))

    if [[ $result -eq 0 ]]; then
        log "PASS" "$name PASSED (${duration}s)"
        case $phase in
            0) ((PHASE0_PASSED++)) ;;
            1) ((PHASE1_PASSED++)) ;;
            2) ((PHASE2_PASSED++)) ;;
        esac
        ((TOTAL_PASSED++))
    else
        log "FAIL" "$name FAILED (exit code: $result, ${duration}s)"
        case $phase in
            0) ((PHASE0_FAILED++)) ;;
            1) ((PHASE1_FAILED++)) ;;
            2) ((PHASE2_FAILED++)) ;;
        esac
        ((TOTAL_FAILED++))
    fi

    return $result
}

# Phase 0: Smoke Test
run_phase0() {
    echo "" >> "$REPORT_FILE"
    echo "--- PHASE 0: SMOKE TEST ---" >> "$REPORT_FILE"
    echo "" >> "$REPORT_FILE"

    echo -e "\n${YELLOW}${BOLD}=== PHASE 0: SMOKE TEST ===${NC}\n"

    if [[ "$SKIP_SMOKE" == "true" ]]; then
        log "WARN" "Skipping Phase 0 (--skip-smoke)"
        return 0
    fi

    run_test 0 "Dashboard + Gateway Smoke" "$SCRIPT_DIR/phase0-smoke/smoke_dashboard_gateway.sh" || true
}

# Phase 1: Edge Apps
run_phase1() {
    echo "" >> "$REPORT_FILE"
    echo "--- PHASE 1: EDGE APPS ---" >> "$REPORT_FILE"
    echo "" >> "$REPORT_FILE"

    echo -e "\n${YELLOW}${BOLD}=== PHASE 1: EDGE APPS ===${NC}\n"

    local apps=("browser" "finance" "calendar" "tasks" "email")

    for app in "${apps[@]}"; do
        if [[ -n "$SPECIFIC_APP" && "$app" != "$SPECIFIC_APP" ]]; then
            continue
        fi

        local script="$SCRIPT_DIR/phase1-${app}/golden_flow.sh"
        run_test 1 "${app^} Golden Flow" "$script" || true
    done
}

# Phase 2: Dashboard Recall
run_phase2() {
    echo "" >> "$REPORT_FILE"
    echo "--- PHASE 2: DASHBOARD RECALL ---" >> "$REPORT_FILE"
    echo "" >> "$REPORT_FILE"

    echo -e "\n${YELLOW}${BOLD}=== PHASE 2: DASHBOARD RECALL ===${NC}\n"

    # Verify all apps
    run_test 2 "Dashboard Recall - All Apps" "$SCRIPT_DIR/phase2-dashboard-recall/verify_all_apps.sh" || true

    # Brain queries (optional)
    if [[ "$SKIP_BRAIN" != "true" ]]; then
        run_test 2 "Brain Query Tests" "$SCRIPT_DIR/phase2-dashboard-recall/brain_queries.sh" || true
    else
        log "WARN" "Skipping Brain queries (--skip-brain)"
    fi
}

# Generate summary
generate_summary() {
    END_TIME=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

    # Calculate totals
    local phase0_total=$((PHASE0_PASSED + PHASE0_FAILED))
    local phase1_total=$((PHASE1_PASSED + PHASE1_FAILED))
    local phase2_total=$((PHASE2_PASSED + PHASE2_FAILED))
    local grand_total=$((TOTAL_PASSED + TOTAL_FAILED))

    # Write summary to report
    cat >> "$REPORT_FILE" <<EOF

================================================================================
                              FINAL SUMMARY
================================================================================

End Time: $END_TIME

Phase 0 (Smoke):          $PHASE0_PASSED / $phase0_total passed
Phase 1 (Edge Apps):      $PHASE1_PASSED / $phase1_total passed
Phase 2 (Dashboard):      $PHASE2_PASSED / $phase2_total passed
----------------------------------------
TOTAL:                    $TOTAL_PASSED / $grand_total passed

EOF

    if [[ $TOTAL_FAILED -eq 0 ]]; then
        echo "VALIDATION STATUS: ALL PASSED" >> "$REPORT_FILE"
    else
        echo "VALIDATION STATUS: $TOTAL_FAILED FAILURES" >> "$REPORT_FILE"
    fi

    echo "" >> "$REPORT_FILE"
    echo "Report saved to: $REPORT_FILE" >> "$REPORT_FILE"
    echo "Results JSON: $RESULTS_FILE" >> "$REPORT_FILE"

    # Generate JSON results
    cat > "$RESULTS_FILE" <<EOF
{
    "validationRun": {
        "startTime": "$START_TIME",
        "endTime": "$END_TIME",
        "environment": "${GATEWAY_URL:-unknown}",
        "testRunId": "6app-$(date +%Y%m%d)-$(date +%H%M%S)"
    },
    "phases": {
        "phase0": {
            "name": "Smoke Test",
            "passed": $PHASE0_PASSED,
            "failed": $PHASE0_FAILED,
            "total": $phase0_total
        },
        "phase1": {
            "name": "Edge Apps",
            "passed": $PHASE1_PASSED,
            "failed": $PHASE1_FAILED,
            "total": $phase1_total,
            "apps": ["browser", "finance", "calendar", "tasks", "email"]
        },
        "phase2": {
            "name": "Dashboard Recall",
            "passed": $PHASE2_PASSED,
            "failed": $PHASE2_FAILED,
            "total": $phase2_total
        }
    },
    "summary": {
        "totalPassed": $TOTAL_PASSED,
        "totalFailed": $TOTAL_FAILED,
        "grandTotal": $grand_total,
        "allPassed": $([ $TOTAL_FAILED -eq 0 ] && echo "true" || echo "false")
    }
}
EOF

    # Print summary to console
    echo ""
    echo -e "${CYAN}======================================================================"
    echo "                         VALIDATION SUMMARY"
    echo "======================================================================${NC}"
    echo ""
    printf "  %-25s %s\n" "Phase 0 (Smoke):" "${PHASE0_PASSED}/${phase0_total} passed"
    printf "  %-25s %s\n" "Phase 1 (Edge Apps):" "${PHASE1_PASSED}/${phase1_total} passed"
    printf "  %-25s %s\n" "Phase 2 (Dashboard):" "${PHASE2_PASSED}/${phase2_total} passed"
    echo "  ----------------------------------------"
    printf "  %-25s %s\n" "TOTAL:" "${TOTAL_PASSED}/${grand_total} passed"
    echo ""

    if [[ $TOTAL_FAILED -eq 0 ]]; then
        echo -e "${GREEN}${BOLD}  ALL 6-APP VALIDATION TESTS PASSED${NC}"
    else
        echo -e "${RED}${BOLD}  $TOTAL_FAILED TEST(S) FAILED${NC}"
    fi

    echo ""
    echo -e "${BLUE}Report saved to:${NC} $REPORT_FILE"
    echo -e "${BLUE}Results JSON:${NC} $RESULTS_FILE"
    echo ""
}

# Main execution
main() {
    print_banner
    init_report

    if [[ "$REPORT_ONLY" == "true" ]]; then
        if [[ -f "$REPORT_FILE" ]]; then
            cat "$REPORT_FILE"
        else
            echo "No previous report found at $REPORT_FILE"
            exit 1
        fi
        exit 0
    fi

    # Run all phases
    run_phase0
    run_phase1
    run_phase2

    # Generate summary
    generate_summary

    # Exit with appropriate code
    if [[ $TOTAL_FAILED -eq 0 ]]; then
        exit 0
    else
        exit 1
    fi
}

# Run
main "$@"
