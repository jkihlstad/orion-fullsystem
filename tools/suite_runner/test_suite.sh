#!/usr/bin/env bash
#
# Test Suite Runner
#
# Runs the full test suite with optional JWT refresh integration.
# This script coordinates running guards, refreshing tokens, and executing tests.
#
# Usage:
#   ./tools/suite_runner/test_suite.sh [options]
#
# Options:
#   --refresh-jwt    Refresh Clerk JWT before running tests
#   --skip-guards    Skip running guard checks
#   --env-file FILE  Specify custom .env file (default: tools/golden_flow/.env)
#   --verbose        Enable verbose output
#   --help           Show this help message
#
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

# Default options
REFRESH_JWT=false
SKIP_GUARDS=false
ENV_FILE="$REPO_ROOT/tools/golden_flow/.env"
VERBOSE=false

# Parse command line arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        --refresh-jwt)
            REFRESH_JWT=true
            shift
            ;;
        --skip-guards)
            SKIP_GUARDS=true
            shift
            ;;
        --env-file)
            ENV_FILE="$2"
            shift 2
            ;;
        --verbose)
            VERBOSE=true
            shift
            ;;
        --help)
            head -30 "$0" | tail -20
            exit 0
            ;;
        *)
            echo "Unknown option: $1"
            echo "Use --help for usage information"
            exit 1
            ;;
    esac
done

log() {
    if [[ "$VERBOSE" == "true" ]]; then
        echo "[test_suite] $*"
    fi
}

echo "========================================"
echo "  Orion Test Suite Runner"
echo "========================================"
echo ""

# Step 1: Run guards (unless skipped)
if [[ "$SKIP_GUARDS" != "true" ]]; then
    echo "[1/4] Running guards..."

    log "Running repo boundary guard..."
    if ! "$REPO_ROOT/tools/guards/guard_repo_boundary.sh" "$REPO_ROOT"; then
        echo "FAIL: Repo boundary guard failed"
        exit 1
    fi

    log "Running secrets guard..."
    if ! "$REPO_ROOT/tools/guards/guard_no_secrets.sh"; then
        echo "FAIL: Secrets guard failed"
        exit 1
    fi

    echo "  Guards passed"
else
    echo "[1/4] Skipping guards (--skip-guards)"
fi

# Step 2: Refresh JWT if requested
if [[ "$REFRESH_JWT" == "true" ]]; then
    echo "[2/4] Refreshing Clerk JWT..."

    if [[ -z "${CLERK_SECRET_KEY:-}" ]]; then
        echo "WARNING: CLERK_SECRET_KEY not set, skipping JWT refresh"
    elif [[ -z "${CLERK_TEST_USER_ID:-}" ]]; then
        echo "WARNING: CLERK_TEST_USER_ID not set, skipping JWT refresh"
    else
        if "$REPO_ROOT/tools/golden_flow/refresh_jwt.sh" "$ENV_FILE"; then
            echo "  JWT refreshed successfully"
        else
            echo "WARNING: JWT refresh failed, continuing with existing token"
        fi
    fi
else
    echo "[2/4] Skipping JWT refresh (use --refresh-jwt to enable)"
fi

# Step 3: Load environment variables
echo "[3/4] Loading environment..."
if [[ -f "$ENV_FILE" ]]; then
    log "Loading environment from $ENV_FILE"
    set -a
    # shellcheck disable=SC1090
    source "$ENV_FILE"
    set +a
    echo "  Loaded $ENV_FILE"
else
    echo "WARNING: Environment file not found: $ENV_FILE"
    echo "  Create it by copying tools/golden_flow/env.example"
fi

# Step 4: Run tests
echo "[4/4] Running tests..."
echo ""

# Check for golden flow script
if [[ -x "$REPO_ROOT/tools/golden_flow/golden_flow.sh" ]]; then
    log "Running golden flow tests..."
    if "$REPO_ROOT/tools/golden_flow/golden_flow.sh"; then
        echo ""
        echo "========================================"
        echo "  All tests passed!"
        echo "========================================"
        exit 0
    else
        echo ""
        echo "========================================"
        echo "  Tests FAILED"
        echo "========================================"
        exit 1
    fi
else
    echo "No test runner found at tools/golden_flow/golden_flow.sh"
    echo "Checking for other test files..."

    # Look for pytest or other test runners
    if [[ -f "$REPO_ROOT/pytest.ini" ]] || [[ -f "$REPO_ROOT/pyproject.toml" ]]; then
        if command -v pytest &> /dev/null; then
            log "Running pytest..."
            pytest "$REPO_ROOT"
            exit $?
        fi
    fi

    echo "No tests configured. Add tests to tools/golden_flow/ or configure pytest."
    exit 0
fi
