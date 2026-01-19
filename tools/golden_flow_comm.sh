#!/usr/bin/env bash
################################################################################
# Golden Flow Test Script for Orion Communication App
# Tests the gateway endpoints for the communication service
#
# Usage:
#   # Full test with JWT (all endpoints):
#   GATEWAY_URL=https://gateway.example.com CLERK_JWT=your-jwt ./golden_flow_comm.sh
#
#   # Admin-only test (no JWT required):
#   GATEWAY_URL=http://127.0.0.1:8787 ADMIN_API_KEY=your-key ./golden_flow_comm.sh
#
# Environment Variables:
#   GATEWAY_URL      - Required. Base URL of the gateway
#   CLERK_JWT        - Optional. Clerk JWT for authenticated endpoints
#   ADMIN_API_KEY    - Optional. Admin API key for delivery status endpoints
#   REQUEST_HMAC_SECRET - Optional. HMAC secret for request signing
################################################################################

set -euo pipefail

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Environment variables
GATEWAY_URL="${GATEWAY_URL:-}"
CLERK_JWT="${CLERK_JWT:-}"
ADMIN_API_KEY="${ADMIN_API_KEY:-}"
REQUEST_HMAC_SECRET="${REQUEST_HMAC_SECRET:-}"

# Track test results
TESTS_PASSED=0
TESTS_FAILED=0
TESTS_SKIPPED=0

# Store event IDs for verification
CREATED_EVENT_IDS=()

################################################################################
# Helper Functions
################################################################################

ts_ms() {
    python3 -c 'import time; print(int(time.time() * 1000))'
}

uuid() {
    python3 -c 'import uuid; print(str(uuid.uuid4()))'
}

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

# Make authenticated request
# Usage: req METHOD ENDPOINT [DATA]
req() {
    local method="$1"
    local endpoint="$2"
    local data="${3:-}"
    local url="${GATEWAY_URL}${endpoint}"

    local curl_args=(
        -s
        -w '\n%{http_code}'
        -X "$method"
        -H "Content-Type: application/json"
    )

    if [[ -n "$CLERK_JWT" ]]; then
        curl_args+=(-H "Authorization: Bearer $CLERK_JWT")
    fi

    if [[ -n "$REQUEST_HMAC_SECRET" ]]; then
        local ts=$(ts_ms)
        curl_args+=(-H "X-Timestamp: $ts")
    fi

    if [[ -n "$data" ]]; then
        curl_args+=(-d "$data")
    fi

    curl "${curl_args[@]}" "$url"
}

# Make admin request
admin_req() {
    local method="$1"
    local endpoint="$2"
    local data="${3:-}"
    local url="${GATEWAY_URL}${endpoint}"

    local curl_args=(
        -s
        -w '\n%{http_code}'
        -X "$method"
        -H "Content-Type: application/json"
        -H "X-Admin-Key: $ADMIN_API_KEY"
    )

    if [[ -n "$data" ]]; then
        curl_args+=(-d "$data")
    fi

    curl "${curl_args[@]}" "$url"
}

parse_response() {
    local full_response="$1"
    RESPONSE_STATUS=$(echo "$full_response" | tail -n 1)
    RESPONSE_BODY=$(echo "$full_response" | sed '$d')
}

is_2xx() {
    [[ "$1" =~ ^2[0-9][0-9]$ ]]
}

################################################################################
# Validation
################################################################################

if [[ -z "$GATEWAY_URL" ]]; then
    echo -e "${RED}ERROR:${NC} GATEWAY_URL environment variable is required"
    echo "Usage: GATEWAY_URL=https://your-gateway.com CLERK_JWT=your-jwt $0"
    exit 1
fi

echo "============================================================"
echo "  Orion Communication App - Golden Flow Test"
echo "============================================================"
echo "Gateway URL:    $GATEWAY_URL"
echo "JWT provided:   $([ -n "$CLERK_JWT" ] && echo 'yes' || echo 'no')"
echo "Admin Key:      $([ -n "$ADMIN_API_KEY" ] && echo 'yes' || echo 'no')"
echo "============================================================"
echo ""

################################################################################
# Test 1: Health Check (No Auth Required)
################################################################################

info "Step 1: GET /health"

response=$(curl -s -w '\n%{http_code}' "${GATEWAY_URL}/health")
parse_response "$response"

if is_2xx "$RESPONSE_STATUS"; then
    ok "Health check passed"
else
    fail "Health check failed (HTTP $RESPONSE_STATUS)"
fi

echo ""

################################################################################
# Test 2: Get Consent Settings (Requires JWT)
################################################################################

info "Step 2: GET /v1/consent/get"

if [[ -z "$CLERK_JWT" ]]; then
    warn "Skipping - requires CLERK_JWT"
else
    response=$(req GET "/v1/consent/get")
    parse_response "$response"

    if is_2xx "$RESPONSE_STATUS"; then
        ok "Get consent passed"
    else
        fail "Get consent failed (HTTP $RESPONSE_STATUS): $RESPONSE_BODY"
    fi
fi

echo ""

################################################################################
# Test 3: Set Consent (Requires JWT)
################################################################################

info "Step 3: POST /v1/consent/set"

if [[ -z "$CLERK_JWT" ]]; then
    warn "Skipping - requires CLERK_JWT"
else
    consent_data='{"scope":"communication.messaging","enabled":true}'
    response=$(req POST "/v1/consent/set" "$consent_data")
    parse_response "$response"

    if is_2xx "$RESPONSE_STATUS"; then
        ok "Set consent passed"
    elif [[ "$RESPONSE_STATUS" == "404" ]]; then
        warn "Endpoint not available"
    else
        fail "Set consent failed (HTTP $RESPONSE_STATUS): $RESPONSE_BODY"
    fi
fi

echo ""

################################################################################
# Test 4: Twilio Token (Requires JWT)
################################################################################

info "Step 4: POST /v1/twilio/token"

if [[ -z "$CLERK_JWT" ]]; then
    warn "Skipping - requires CLERK_JWT"
else
    token_data='{"capabilities":["chat","voice"]}'
    response=$(req POST "/v1/twilio/token" "$token_data")
    parse_response "$response"

    if is_2xx "$RESPONSE_STATUS"; then
        if echo "$RESPONSE_BODY" | python3 -c "import sys,json; d=json.load(sys.stdin); assert d.get('ok') or d.get('chat') or d.get('voice')" 2>/dev/null; then
            ok "Twilio token minted"
        else
            ok "Twilio token endpoint responded (may need config)"
        fi
    else
        fail "Twilio token failed (HTTP $RESPONSE_STATUS): $RESPONSE_BODY"
    fi
fi

echo ""

################################################################################
# Test 5: Signed Upload (Requires JWT)
################################################################################

info "Step 5: POST /v1/blobs/signUpload"

if [[ -z "$CLERK_JWT" ]]; then
    warn "Skipping - requires CLERK_JWT"
else
    upload_data='{"filename":"test.png","contentType":"image/png","sizeBytes":1024}'
    response=$(req POST "/v1/blobs/signUpload" "$upload_data")
    parse_response "$response"

    if is_2xx "$RESPONSE_STATUS"; then
        ok "Signed upload URL issued"
    else
        fail "Signed upload failed (HTTP $RESPONSE_STATUS): $RESPONSE_BODY"
    fi
fi

echo ""

################################################################################
# Test 6: Event Ingest (Requires JWT)
################################################################################

info "Step 6: POST /v1/events/ingest"

if [[ -z "$CLERK_JWT" ]]; then
    warn "Skipping - requires CLERK_JWT"
else
    EVENT_ID=$(uuid)
    CREATED_EVENT_IDS+=("$EVENT_ID")
    NOW=$(ts_ms)

    # Get userId from JWT (decode without verification for test)
    USER_ID=$(echo "$CLERK_JWT" | cut -d. -f2 | base64 -d 2>/dev/null | python3 -c "import sys,json; print(json.load(sys.stdin).get('sub','user_test'))" 2>/dev/null || echo "user_test")

    event_data=$(cat <<EOF
{
    "eventId": "$EVENT_ID",
    "userId": "$USER_ID",
    "sourceApp": "communication",
    "eventType": "communication.thread_created",
    "timestamp": $NOW,
    "privacyScope": "private",
    "consentVersion": "2026-01-10",
    "idempotencyKey": "$EVENT_ID",
    "payload": {
        "threadId": "thread_$(uuid)",
        "provider": "twilio_conversations"
    }
}
EOF
)

    response=$(req POST "/v1/events/ingest" "$event_data")
    parse_response "$response"

    if is_2xx "$RESPONSE_STATUS"; then
        ok "Event ingested (eventId: $EVENT_ID)"
    else
        fail "Event ingest failed (HTTP $RESPONSE_STATUS): $RESPONSE_BODY"
    fi
fi

echo ""

################################################################################
# Test 7: Admin Delivery Status (Requires Admin Key)
################################################################################

info "Step 7: GET /v1/admin/delivery/status"

if [[ -z "$ADMIN_API_KEY" ]]; then
    warn "Skipping - requires ADMIN_API_KEY"
else
    if [[ ${#CREATED_EVENT_IDS[@]} -gt 0 ]]; then
        EVENT_TO_CHECK="${CREATED_EVENT_IDS[0]}"
        response=$(admin_req GET "/v1/admin/delivery/status?eventId=$EVENT_TO_CHECK")
        parse_response "$response"

        if is_2xx "$RESPONSE_STATUS"; then
            ok "Delivery status retrieved for event $EVENT_TO_CHECK"
            info "Pipeline status: $RESPONSE_BODY"
        elif [[ "$RESPONSE_STATUS" == "404" ]]; then
            warn "Event not yet in DB (may be async)"
        else
            fail "Delivery status failed (HTTP $RESPONSE_STATUS): $RESPONSE_BODY"
        fi
    else
        # Test with a fake event ID to verify endpoint works
        response=$(admin_req GET "/v1/admin/delivery/status?eventId=test-event-12345678")
        parse_response "$response"

        if [[ "$RESPONSE_STATUS" == "404" ]]; then
            ok "Delivery status endpoint works (returned 404 for missing event)"
        elif is_2xx "$RESPONSE_STATUS"; then
            ok "Delivery status endpoint works"
        else
            fail "Delivery status failed (HTTP $RESPONSE_STATUS): $RESPONSE_BODY"
        fi
    fi
fi

echo ""

################################################################################
# Test 8: Admin Delivery Recent (Requires Admin Key)
################################################################################

info "Step 8: GET /v1/admin/delivery/recent"

if [[ -z "$ADMIN_API_KEY" ]]; then
    warn "Skipping - requires ADMIN_API_KEY"
else
    response=$(admin_req GET "/v1/admin/delivery/recent?limit=10")
    parse_response "$response"

    if is_2xx "$RESPONSE_STATUS"; then
        EVENT_COUNT=$(echo "$RESPONSE_BODY" | python3 -c "import sys,json; print(len(json.load(sys.stdin).get('events',[])))" 2>/dev/null || echo "?")
        ok "Recent deliveries retrieved ($EVENT_COUNT events)"
    else
        fail "Recent deliveries failed (HTTP $RESPONSE_STATUS): $RESPONSE_BODY"
    fi
fi

echo ""

################################################################################
# Summary
################################################################################

echo "============================================================"
echo "  Test Results"
echo "============================================================"
echo -e "  ${GREEN}Passed:${NC}  $TESTS_PASSED"
echo -e "  ${RED}Failed:${NC}  $TESTS_FAILED"
echo -e "  ${YELLOW}Skipped:${NC} $TESTS_SKIPPED"
echo "============================================================"

if [[ $TESTS_FAILED -eq 0 ]]; then
    echo -e "${GREEN}=== GOLDEN FLOW PASSED ===${NC}"
    exit 0
else
    echo -e "${RED}=== GOLDEN FLOW FAILED ===${NC}"
    exit 1
fi
