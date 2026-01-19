#!/usr/bin/env bash
################################################################################
# release_check_backend.sh - Backend Smoke Test for Release Checks
# Window 89 - Backend Smoke Tests
#
# This script is designed to be called from release_check_all.sh as step [7.5/8].
# It runs the backend smoke tests only if BRAIN_DEV_URL is configured.
#
# Usage:
#   # As standalone:
#   GATEWAY_URL=... USER_JWT=... ./release_check_backend.sh
#
#   # Called from release_check_all.sh:
#   # (inherits environment variables from parent script)
#
# Environment Variables (inherited or set):
#   GATEWAY_URL       - Required. Edge gateway URL
#   USER_JWT          - Required. User JWT for authenticated requests
#   BRAIN_DEV_URL     - Optional. If not set, backend smoke is skipped
#   BRAIN_DEV_KEY     - Optional. Dev API key for Brain service
#   ADMIN_KEY         - Optional. Admin key for gateway
#   NEO4J_URL         - Optional. Defaults to http://localhost:7474
#   NEO4J_USER        - Optional. Defaults to neo4j
#   NEO4J_PASS        - Optional. Defaults to testpassword
#
# Exit Codes:
#   0 - Passed or skipped
#   1 - Failed
################################################################################

set -euo pipefail

# Script location
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo ""
echo -e "${BLUE}[7.5/8]${NC} Backend Smoke Test"
echo "----------------------------------------"

# Check if BRAIN_DEV_URL is set
if [[ -z "${BRAIN_DEV_URL:-}" ]]; then
    echo -e "${YELLOW}[SKIP]${NC} Backend smoke test skipped - BRAIN_DEV_URL not set"
    echo "       Set BRAIN_DEV_URL to enable full backend smoke testing"
    exit 0
fi

# Check required variables
if [[ -z "${GATEWAY_URL:-}" ]]; then
    echo -e "${RED}[FAIL]${NC} GATEWAY_URL is required for backend smoke test"
    exit 1
fi

if [[ -z "${USER_JWT:-}" ]]; then
    echo -e "${RED}[FAIL]${NC} USER_JWT is required for backend smoke test"
    exit 1
fi

# Check if backend_smoke.sh exists
BACKEND_SMOKE_SCRIPT="${SCRIPT_DIR}/backend_smoke.sh"
if [[ ! -x "$BACKEND_SMOKE_SCRIPT" ]]; then
    echo -e "${RED}[FAIL]${NC} backend_smoke.sh not found or not executable at:"
    echo "       $BACKEND_SMOKE_SCRIPT"
    exit 1
fi

# Run the backend smoke test
echo "Running backend smoke test..."
echo ""

if "$BACKEND_SMOKE_SCRIPT"; then
    echo ""
    echo -e "${GREEN}[PASS]${NC} Backend smoke test passed"
    exit 0
else
    echo ""
    echo -e "${RED}[FAIL]${NC} Backend smoke test failed"
    exit 1
fi
