#!/usr/bin/env bash
################################################################################
# backend_smoke.sh - Full Backend Smoke Test for Orion
# Window 89 - Backend Smoke Tests
#
# This script runs a complete backend smoke test:
#   1. Check Neo4j is reachable
#   2. Check Convex is reachable (optional)
#   3. Run golden flow and capture traceId
#   4. Call Brain dev endpoint to process the traceId
#   5. Assert Neo4j has nodes with the traceId
#
# Usage:
#   # Minimal (local Neo4j only):
#   GATEWAY_URL=http://localhost:8787 USER_JWT=... ./backend_smoke.sh
#
#   # Full with Brain integration:
#   GATEWAY_URL=https://gateway.example.com \
#   USER_JWT=... \
#   ADMIN_KEY=... \
#   BRAIN_DEV_URL=http://localhost:3000 \
#   BRAIN_DEV_KEY=... \
#   ./backend_smoke.sh
#
# Required Environment Variables:
#   GATEWAY_URL       - Base URL of the edge gateway
#   USER_JWT          - User JWT for authenticated requests
#
# Optional Environment Variables:
#   ADMIN_KEY         - Admin API key for gateway admin endpoints
#   BRAIN_DEV_URL     - Brain service dev endpoint base URL
#   BRAIN_DEV_KEY     - Brain service dev API key
#   CONVEX_URL        - Convex deployment URL (if set, checks Convex health)
#   NEO4J_URL         - Neo4j HTTP endpoint (default: http://localhost:7474)
#   NEO4J_USER        - Neo4j username (default: neo4j)
#   NEO4J_PASS        - Neo4j password (default: testpassword)
#   SKIP_GOLDEN_FLOW  - Set to "true" to skip golden flow (for infrastructure testing)
#   TRACE_ID_OVERRIDE - Use this traceId instead of running golden flow
#
# Exit Codes:
#   0 - All checks passed
#   1 - One or more checks failed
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

# Configuration
GATEWAY_URL="${GATEWAY_URL:-}"
USER_JWT="${USER_JWT:-}"
ADMIN_KEY="${ADMIN_KEY:-}"
BRAIN_DEV_URL="${BRAIN_DEV_URL:-}"
BRAIN_DEV_KEY="${BRAIN_DEV_KEY:-}"
CONVEX_URL="${CONVEX_URL:-}"
NEO4J_URL="${NEO4J_URL:-http://localhost:7474}"
NEO4J_USER="${NEO4J_USER:-neo4j}"
NEO4J_PASS="${NEO4J_PASS:-testpassword}"
SKIP_GOLDEN_FLOW="${SKIP_GOLDEN_FLOW:-false}"
TRACE_ID_OVERRIDE="${TRACE_ID_OVERRIDE:-}"

# Test tracking
TESTS_PASSED=0
TESTS_FAILED=0
TESTS_SKIPPED=0

################################################################################
# Helper Functions
################################################################################

ok() {
    echo -e "${GREEN}[PASS]${NC} $1"
    ((TESTS_PASSED++)) || true
}

warn() {
    echo -e "${YELLOW}[SKIP]${NC} $1"
    ((TESTS_SKIPPED++)) || true
}

fail() {
    echo -e "${RED}[FAIL]${NC} $1"
    ((TESTS_FAILED++)) || true
}

info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

uuid() {
    python3 -c 'import uuid; print(str(uuid.uuid4()))'
}

ts_ms() {
    python3 -c 'import time; print(int(time.time() * 1000))'
}

################################################################################
# Validation
################################################################################

echo "============================================================"
echo "  Orion Backend Smoke Test"
echo "============================================================"
echo "Gateway URL:     ${GATEWAY_URL:-<not set>}"
echo "Neo4j URL:       $NEO4J_URL"
echo "Brain Dev URL:   ${BRAIN_DEV_URL:-<not set>}"
echo "Convex URL:      ${CONVEX_URL:-<not set>}"
echo "============================================================"
echo ""

if [[ -z "$GATEWAY_URL" ]]; then
    echo -e "${RED}ERROR:${NC} GATEWAY_URL is required"
    exit 1
fi

if [[ -z "$USER_JWT" && "$SKIP_GOLDEN_FLOW" != "true" && -z "$TRACE_ID_OVERRIDE" ]]; then
    echo -e "${RED}ERROR:${NC} USER_JWT is required (or set SKIP_GOLDEN_FLOW=true)"
    exit 1
fi

################################################################################
# Step 1: Check Neo4j is reachable
################################################################################

info "Step 1: Checking Neo4j connectivity"

NEO4J_HEALTH=$(curl -s -o /dev/null -w "%{http_code}" -u "${NEO4J_USER}:${NEO4J_PASS}" "${NEO4J_URL}" 2>/dev/null || echo "000")

if [[ "$NEO4J_HEALTH" == "200" ]]; then
    ok "Neo4j is reachable at $NEO4J_URL"
else
    fail "Neo4j not reachable at $NEO4J_URL (HTTP $NEO4J_HEALTH)"
fi

echo ""

################################################################################
# Step 2: Check Convex is reachable (optional)
################################################################################

info "Step 2: Checking Convex connectivity"

if [[ -z "$CONVEX_URL" ]]; then
    warn "Skipping - CONVEX_URL not set"
else
    # Convex health check - try the base URL
    CONVEX_HEALTH=$(curl -s -o /dev/null -w "%{http_code}" "${CONVEX_URL}" 2>/dev/null || echo "000")

    if [[ "$CONVEX_HEALTH" =~ ^[23][0-9][0-9]$ ]]; then
        ok "Convex is reachable at $CONVEX_URL"
    else
        fail "Convex not reachable at $CONVEX_URL (HTTP $CONVEX_HEALTH)"
    fi
fi

echo ""

################################################################################
# Step 3: Run golden flow and capture traceId
################################################################################

info "Step 3: Running golden flow to ingest test event"

TRACE_ID=""

if [[ -n "$TRACE_ID_OVERRIDE" ]]; then
    TRACE_ID="$TRACE_ID_OVERRIDE"
    info "Using provided traceId: $TRACE_ID"
    ok "traceId override used"
elif [[ "$SKIP_GOLDEN_FLOW" == "true" ]]; then
    warn "Skipping - SKIP_GOLDEN_FLOW is set"
else
    # Generate a unique eventId/traceId
    TRACE_ID=$(uuid)
    NOW=$(ts_ms)

    # Decode userId from JWT
    USER_ID=$(echo "$USER_JWT" | cut -d. -f2 | base64 -d 2>/dev/null | python3 -c "import sys,json; print(json.load(sys.stdin).get('sub','user_smoke_test'))" 2>/dev/null || echo "user_smoke_test")

    # Create event payload
    EVENT_PAYLOAD=$(cat <<EOF
{
    "eventId": "$TRACE_ID",
    "userId": "$USER_ID",
    "sourceApp": "smoke_test",
    "eventType": "smoke_test.backend_check",
    "timestamp": $NOW,
    "privacyScope": "private",
    "consentVersion": "2026-01-10",
    "idempotencyKey": "$TRACE_ID",
    "traceId": "$TRACE_ID",
    "payload": {
        "testType": "backend_smoke",
        "timestamp": $NOW
    }
}
EOF
)

    # Ingest the event
    INGEST_RESPONSE=$(curl -s -w '\n%{http_code}' \
        -X POST \
        -H "Content-Type: application/json" \
        -H "Authorization: Bearer $USER_JWT" \
        -d "$EVENT_PAYLOAD" \
        "${GATEWAY_URL}/v1/events/ingest" 2>/dev/null)

    INGEST_STATUS=$(echo "$INGEST_RESPONSE" | tail -n 1)
    INGEST_BODY=$(echo "$INGEST_RESPONSE" | sed '$d')

    if [[ "$INGEST_STATUS" =~ ^2[0-9][0-9]$ ]]; then
        ok "Event ingested with traceId: $TRACE_ID"
    else
        fail "Event ingest failed (HTTP $INGEST_STATUS): $INGEST_BODY"
        TRACE_ID=""
    fi
fi

echo ""

################################################################################
# Step 4: Call Brain dev endpoint to process traceId
################################################################################

info "Step 4: Triggering Brain to process traceId"

if [[ -z "$BRAIN_DEV_URL" ]]; then
    warn "Skipping - BRAIN_DEV_URL not set"
elif [[ -z "$TRACE_ID" ]]; then
    warn "Skipping - no traceId available"
else
    # Build the request to Brain dev endpoint
    BRAIN_PAYLOAD=$(cat <<EOF
{
    "traceId": "$TRACE_ID"
}
EOF
)

    BRAIN_HEADERS="-H \"Content-Type: application/json\""
    if [[ -n "$BRAIN_DEV_KEY" ]]; then
        BRAIN_HEADERS="$BRAIN_HEADERS -H \"X-Dev-Key: $BRAIN_DEV_KEY\""
    fi

    # POST to /internal/dev/consumeOnce
    BRAIN_RESPONSE=$(curl -s -w '\n%{http_code}' \
        -X POST \
        -H "Content-Type: application/json" \
        ${BRAIN_DEV_KEY:+-H "X-Dev-Key: $BRAIN_DEV_KEY"} \
        -d "$BRAIN_PAYLOAD" \
        "${BRAIN_DEV_URL}/internal/dev/consumeOnce" 2>/dev/null)

    BRAIN_STATUS=$(echo "$BRAIN_RESPONSE" | tail -n 1)
    BRAIN_BODY=$(echo "$BRAIN_RESPONSE" | sed '$d')

    if [[ "$BRAIN_STATUS" =~ ^2[0-9][0-9]$ ]]; then
        ok "Brain processed traceId: $TRACE_ID"
        info "Brain response: $BRAIN_BODY"
    else
        fail "Brain dev endpoint failed (HTTP $BRAIN_STATUS): $BRAIN_BODY"
    fi
fi

echo ""

################################################################################
# Step 5: Assert Neo4j has nodes with traceId
################################################################################

info "Step 5: Asserting traceId exists in Neo4j"

if [[ -z "$TRACE_ID" ]]; then
    warn "Skipping - no traceId available"
else
    # Allow some time for async processing
    sleep 2

    # Use the neo4j_assert_trace.sh script if available, otherwise inline
    if [[ -x "${SCRIPT_DIR}/neo4j_assert_trace.sh" ]]; then
        if NEO4J_URL="$NEO4J_URL" NEO4J_USER="$NEO4J_USER" NEO4J_PASS="$NEO4J_PASS" \
           "${SCRIPT_DIR}/neo4j_assert_trace.sh" "$TRACE_ID"; then
            ((TESTS_PASSED++)) || true
        else
            ((TESTS_FAILED++)) || true
        fi
    else
        # Inline Neo4j query
        TX_ENDPOINT="${NEO4J_URL}/db/neo4j/tx/commit"
        CYPHER_QUERY=$(cat <<EOF
{
  "statements": [
    {
      "statement": "MATCH (n) WHERE n.traceId = \$traceId RETURN count(n) AS nodeCount",
      "parameters": {
        "traceId": "$TRACE_ID"
      }
    }
  ]
}
EOF
)
        NEO4J_RESPONSE=$(curl -s -X POST \
            -H "Content-Type: application/json" \
            -H "Accept: application/json" \
            -u "${NEO4J_USER}:${NEO4J_PASS}" \
            -d "$CYPHER_QUERY" \
            "$TX_ENDPOINT" 2>/dev/null)

        NODE_COUNT=$(echo "$NEO4J_RESPONSE" | python3 -c "
import sys, json
try:
    data = json.load(sys.stdin)
    count = data['results'][0]['data'][0]['row'][0]
    print(count)
except:
    print('0')
" 2>/dev/null)

        if [[ "$NODE_COUNT" -gt 0 ]]; then
            ok "Found $NODE_COUNT node(s) with traceId in Neo4j"
        else
            fail "No nodes found with traceId: $TRACE_ID"
        fi
    fi
fi

echo ""

################################################################################
# Summary
################################################################################

echo "============================================================"
echo "  Backend Smoke Test Results"
echo "============================================================"
echo -e "  ${GREEN}Passed:${NC}  $TESTS_PASSED"
echo -e "  ${RED}Failed:${NC}  $TESTS_FAILED"
echo -e "  ${YELLOW}Skipped:${NC} $TESTS_SKIPPED"
echo "============================================================"

if [[ $TESTS_FAILED -eq 0 ]]; then
    echo -e "${GREEN}=== BACKEND SMOKE TEST PASSED ===${NC}"
    exit 0
else
    echo -e "${RED}=== BACKEND SMOKE TEST FAILED ===${NC}"
    exit 1
fi
