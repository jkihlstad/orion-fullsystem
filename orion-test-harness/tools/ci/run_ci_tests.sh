#!/usr/bin/env bash
#
# Orion 6-App CI Test Runner
# Non-interactive test runner for CI/CD pipelines
#
# Exit codes:
#   0 - All tests passed
#   1 - One or more tests failed
#   2 - Configuration error
#   3 - Timeout error
#
# Usage: ./run_ci_tests.sh [options]
#
# Options:
#   --junit FILE       Output JUnit XML to FILE
#   --timeout SECONDS  Test timeout in seconds (default: 600)
#   --phase PHASE      Run specific phase (0, 1, 2, or all)
#   --app APP          Run specific app only
#   --skip-brain       Skip Brain query tests
#   --fail-fast        Exit on first failure
#   --quiet            Minimal output
#   --help             Show this help
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLS_DIR="$(dirname "$SCRIPT_DIR")"
SPINE_STATE_DIR="/tmp/orion_spine"

# Exit codes
EXIT_SUCCESS=0
EXIT_FAILURE=1
EXIT_CONFIG_ERROR=2
EXIT_TIMEOUT=3

# Options
JUNIT_FILE=""
TIMEOUT_SECONDS=600
PHASE="all"
SPECIFIC_APP=""
SKIP_BRAIN=false
FAIL_FAST=false
QUIET=false

# Results
declare -a TEST_RESULTS
TESTS_PASSED=0
TESTS_FAILED=0
TESTS_SKIPPED=0
START_TIME=""
END_TIME=""

# Parse arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        --junit) JUNIT_FILE="$2"; shift 2 ;;
        --timeout) TIMEOUT_SECONDS="$2"; shift 2 ;;
        --phase) PHASE="$2"; shift 2 ;;
        --app) SPECIFIC_APP="$2"; shift 2 ;;
        --skip-brain) SKIP_BRAIN=true; shift ;;
        --fail-fast) FAIL_FAST=true; shift ;;
        --quiet) QUIET=true; shift ;;
        --help|-h)
            head -20 "$0" | grep -E "^#" | sed 's/^# *//'
            exit 0
            ;;
        *) echo "Unknown option: $1"; exit $EXIT_CONFIG_ERROR ;;
    esac
done

# Logging
log() {
    [[ "$QUIET" != "true" ]] && echo "$@"
}

log_error() {
    echo "$@" >&2
}

# Source libraries
source "$TOOLS_DIR/lib/http.sh" 2>/dev/null || true
load_env 2>/dev/null || {
    log_error "ERROR: Failed to load environment"
    log_error "Ensure GATEWAY_URL and CLERK_JWT are set"
    exit $EXIT_CONFIG_ERROR
}

# Validate environment
validate_environment() {
    local errors=0

    if [[ -z "${GATEWAY_URL:-}" ]]; then
        log_error "ERROR: GATEWAY_URL not set"
        ((errors++))
    fi

    if [[ -z "${CLERK_JWT:-}" ]]; then
        log_error "ERROR: CLERK_JWT not set"
        ((errors++))
    fi

    if [[ $errors -gt 0 ]]; then
        exit $EXIT_CONFIG_ERROR
    fi
}

# Initialize
initialize() {
    mkdir -p "$SPINE_STATE_DIR"
    START_TIME=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

    log "=============================================="
    log "  Orion 6-App CI Test Runner"
    log "=============================================="
    log ""
    log "Start Time: $START_TIME"
    log "Timeout: ${TIMEOUT_SECONDS}s"
    log "Phase: $PHASE"
    [[ -n "$SPECIFIC_APP" ]] && log "App: $SPECIFIC_APP"
    [[ -n "$JUNIT_FILE" ]] && log "JUnit Output: $JUNIT_FILE"
    log ""
}

# Run a single test with timeout
run_test() {
    local name="$1"
    local script="$2"
    local phase="$3"

    log "Running: $name"

    local start_time
    start_time=$(date +%s)

    local result=0
    local output=""
    local error_output=""

    if [[ ! -f "$script" ]]; then
        log "  SKIP: Script not found"
        ((TESTS_SKIPPED++))
        TEST_RESULTS+=("$name|skipped|0|Script not found")
        return 0
    fi

    # Run with timeout
    set +e
    if [[ "$QUIET" == "true" ]]; then
        output=$(timeout "${TIMEOUT_SECONDS}s" bash "$script" 2>&1)
        result=$?
    else
        output=$(timeout "${TIMEOUT_SECONDS}s" bash "$script" 2>&1 | tee /dev/stderr)
        result=$?
    fi
    set -e

    local end_time
    end_time=$(date +%s)
    local duration=$((end_time - start_time))

    # Check for timeout
    if [[ $result -eq 124 ]]; then
        log "  TIMEOUT after ${TIMEOUT_SECONDS}s"
        ((TESTS_FAILED++))
        TEST_RESULTS+=("$name|failed|$duration|Timeout after ${TIMEOUT_SECONDS}s")

        if [[ "$FAIL_FAST" == "true" ]]; then
            log "Fail-fast enabled, exiting..."
            finalize
            exit $EXIT_TIMEOUT
        fi
        return 1
    fi

    # Record result
    if [[ $result -eq 0 ]]; then
        log "  PASS (${duration}s)"
        ((TESTS_PASSED++))
        TEST_RESULTS+=("$name|passed|$duration|")
    else
        log "  FAIL (exit code: $result, ${duration}s)"
        ((TESTS_FAILED++))
        # Capture last few lines of output for error message
        error_output=$(echo "$output" | tail -5 | tr '\n' ' ')
        TEST_RESULTS+=("$name|failed|$duration|Exit code $result: $error_output")

        if [[ "$FAIL_FAST" == "true" ]]; then
            log "Fail-fast enabled, exiting..."
            finalize
            exit $EXIT_FAILURE
        fi
    fi

    return $result
}

# Run Phase 0
run_phase0() {
    log ""
    log "=== PHASE 0: SMOKE TEST ==="
    log ""

    run_test "smoke-dashboard-gateway" "$TOOLS_DIR/phase0-smoke/smoke_dashboard_gateway.sh" 0 || true
}

# Run Phase 1
run_phase1() {
    log ""
    log "=== PHASE 1: EDGE APPS ==="
    log ""

    local apps=("browser" "finance" "calendar" "tasks" "email")

    for app in "${apps[@]}"; do
        if [[ -n "$SPECIFIC_APP" && "$app" != "$SPECIFIC_APP" ]]; then
            continue
        fi

        run_test "${app}-golden-flow" "$TOOLS_DIR/phase1-${app}/golden_flow.sh" 1 || true
    done
}

# Run Phase 2
run_phase2() {
    log ""
    log "=== PHASE 2: DASHBOARD RECALL ==="
    log ""

    run_test "dashboard-recall" "$TOOLS_DIR/phase2-dashboard-recall/verify_all_apps.sh" 2 || true

    if [[ "$SKIP_BRAIN" != "true" ]]; then
        run_test "brain-queries" "$TOOLS_DIR/phase2-dashboard-recall/brain_queries.sh" 2 || true
    else
        log "Skipping brain queries (--skip-brain)"
        ((TESTS_SKIPPED++))
        TEST_RESULTS+=("brain-queries|skipped|0|Skipped via --skip-brain")
    fi
}

# Generate JUnit XML
generate_junit() {
    if [[ -z "$JUNIT_FILE" ]]; then
        return
    fi

    local total=$((TESTS_PASSED + TESTS_FAILED + TESTS_SKIPPED))

    cat > "$JUNIT_FILE" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<testsuites name="Orion 6-App Tests" tests="$total" failures="$TESTS_FAILED" skipped="$TESTS_SKIPPED" time="0">
  <testsuite name="orion-6app" tests="$total" failures="$TESTS_FAILED" skipped="$TESTS_SKIPPED">
EOF

    for result in "${TEST_RESULTS[@]}"; do
        IFS='|' read -r name status duration message <<< "$result"

        echo "    <testcase name=\"$name\" classname=\"orion.6app\" time=\"$duration\">" >> "$JUNIT_FILE"

        case $status in
            passed)
                # No additional elements needed
                ;;
            failed)
                echo "      <failure message=\"Test failed\"><![CDATA[$message]]></failure>" >> "$JUNIT_FILE"
                ;;
            skipped)
                echo "      <skipped message=\"$message\"/>" >> "$JUNIT_FILE"
                ;;
        esac

        echo "    </testcase>" >> "$JUNIT_FILE"
    done

    cat >> "$JUNIT_FILE" <<EOF
  </testsuite>
</testsuites>
EOF

    log "JUnit XML written to: $JUNIT_FILE"
}

# Finalize and report
finalize() {
    END_TIME=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

    log ""
    log "=============================================="
    log "                 SUMMARY"
    log "=============================================="
    log ""
    log "End Time: $END_TIME"
    log "Tests Passed: $TESTS_PASSED"
    log "Tests Failed: $TESTS_FAILED"
    log "Tests Skipped: $TESTS_SKIPPED"
    log ""

    # Save results to JSON
    cat > "$SPINE_STATE_DIR/ci_test_results.json" <<EOF
{
    "startTime": "$START_TIME",
    "endTime": "$END_TIME",
    "passed": $TESTS_PASSED,
    "failed": $TESTS_FAILED,
    "skipped": $TESTS_SKIPPED,
    "success": $([ $TESTS_FAILED -eq 0 ] && echo "true" || echo "false"),
    "phase": "$PHASE",
    "app": "${SPECIFIC_APP:-all}",
    "environment": "${GATEWAY_URL:-unknown}"
}
EOF

    # Generate JUnit if requested
    generate_junit
}

# Main
main() {
    validate_environment
    initialize

    # Run requested phases
    case $PHASE in
        0)
            run_phase0
            ;;
        1)
            run_phase1
            ;;
        2)
            run_phase2
            ;;
        all|"")
            run_phase0
            run_phase1
            run_phase2
            ;;
        *)
            log_error "ERROR: Invalid phase: $PHASE"
            exit $EXIT_CONFIG_ERROR
            ;;
    esac

    finalize

    # Exit with appropriate code
    if [[ $TESTS_FAILED -eq 0 ]]; then
        log "ALL TESTS PASSED"
        exit $EXIT_SUCCESS
    else
        log "TESTS FAILED: $TESTS_FAILED"
        exit $EXIT_FAILURE
    fi
}

# Run
main "$@"
