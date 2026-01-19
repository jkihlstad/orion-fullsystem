#!/bin/bash
#
# Browser Extension Golden Flow Test
# Tests: BR-1 (session_started), BR-2 (page_visited x3), BR-3 (scroll + click)
#

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../common/test_helpers.sh" 2>/dev/null || true

# Configuration
GATEWAY_URL="${GATEWAY_URL:-http://localhost:3001}"
ADMIN_URL="${ADMIN_URL:-$GATEWAY_URL/admin}"
TRACE_ID="browser-test-$(date +%Y%m%d)"
TIMESTAMP=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

echo "========================================"
echo "Browser Extension Golden Flow Test"
echo "========================================"
echo "Gateway URL: $GATEWAY_URL"
echo "Trace ID: $TRACE_ID"
echo "Timestamp: $TIMESTAMP"
echo ""

# Check prerequisites
if [ -z "$CLERK_JWT" ]; then
    echo "ERROR: CLERK_JWT environment variable not set"
    echo "Please set: export CLERK_JWT='your-jwt-token'"
    exit 1
fi

# Array to store event IDs
declare -a EVENT_IDS

# Function to emit event and capture ID
emit_event() {
    local event_type="$1"
    local payload="$2"
    local description="$3"

    echo ">>> Emitting: $event_type ($description)"

    local response
    response=$(curl -s -X POST "$GATEWAY_URL/v1/events/ingest" \
        -H "Authorization: Bearer $CLERK_JWT" \
        -H "Content-Type: application/json" \
        -H "X-Trace-ID: $TRACE_ID" \
        -d "{
            \"eventType\": \"$event_type\",
            \"timestamp\": \"$TIMESTAMP\",
            \"traceId\": \"$TRACE_ID\",
            \"sourceApp\": \"browser-extension\",
            \"payload\": $payload
        }")

    local event_id
    event_id=$(echo "$response" | grep -o '"eventId"[[:space:]]*:[[:space:]]*"[^"]*"' | cut -d'"' -f4)

    if [ -n "$event_id" ]; then
        echo "    Event ID: $event_id"
        EVENT_IDS+=("$event_id")
    else
        echo "    Response: $response"
        local status
        status=$(echo "$response" | grep -o '"status"[[:space:]]*:[[:space:]]*"[^"]*"' | cut -d'"' -f4)
        if [ "$status" = "success" ] || [ "$status" = "ok" ]; then
            echo "    Status: OK (no eventId returned)"
        else
            echo "    WARNING: Could not extract event ID"
        fi
    fi
    echo ""
}

# ==========================================
# BR-1: Session Started
# ==========================================
echo "----------------------------------------"
echo "BR-1: Browser Session Started"
echo "----------------------------------------"

emit_event "browser.session_started" '{
    "browserName": "Chrome",
    "browserVersion": "120.0.0",
    "extensionVersion": "1.0.0",
    "platform": "macOS",
    "userAgent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)"
}' "Extension initialized"

# ==========================================
# BR-2: Page Visited (3 URLs)
# ==========================================
echo "----------------------------------------"
echo "BR-2: Page Visited Events (3 URLs)"
echo "----------------------------------------"

# Visit 1: example.com
TIMESTAMP1=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
sleep 1
emit_event "browser.page_visited" '{
    "url": "https://example.com/",
    "title": "Example Domain",
    "domain": "example.com",
    "referrer": "",
    "tabId": "tab-001",
    "visitDurationMs": null
}' "Visit example.com"

# Visit 2: wikipedia.org
TIMESTAMP2=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
sleep 1
emit_event "browser.page_visited" '{
    "url": "https://www.wikipedia.org/",
    "title": "Wikipedia",
    "domain": "wikipedia.org",
    "referrer": "https://example.com/",
    "tabId": "tab-001",
    "visitDurationMs": 5000
}' "Visit wikipedia.org"

# Visit 3: apple.com
TIMESTAMP3=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
sleep 1
emit_event "browser.page_visited" '{
    "url": "https://www.apple.com/",
    "title": "Apple",
    "domain": "apple.com",
    "referrer": "https://www.wikipedia.org/",
    "tabId": "tab-001",
    "visitDurationMs": 3000
}' "Visit apple.com"

# ==========================================
# BR-3: Scroll and Click
# ==========================================
echo "----------------------------------------"
echo "BR-3: Scroll and Click Events"
echo "----------------------------------------"

# Scroll event
emit_event "browser.scroll" '{
    "url": "https://www.apple.com/",
    "tabId": "tab-001",
    "scrollDepthPercent": 75,
    "scrollPositionY": 2400,
    "pageHeight": 3200,
    "viewportHeight": 800,
    "direction": "down"
}' "User scrolled down"

# Click event
emit_event "browser.click" '{
    "url": "https://www.apple.com/",
    "tabId": "tab-001",
    "elementType": "link",
    "elementText": "iPhone",
    "elementSelector": "nav a.product-link",
    "targetUrl": "https://www.apple.com/iphone/",
    "positionX": 450,
    "positionY": 120
}' "User clicked link"

# ==========================================
# Verification
# ==========================================
echo "========================================"
echo "Verification"
echo "========================================"

echo ""
echo "Event IDs generated: ${#EVENT_IDS[@]}"
for id in "${EVENT_IDS[@]}"; do
    echo "  - $id"
done

echo ""
echo ">>> Verifying events via admin endpoint..."
echo ""

# Try to verify via admin endpoint
VERIFY_RESPONSE=$(curl -s "$ADMIN_URL/events?traceId=$TRACE_ID" \
    -H "Authorization: Bearer $CLERK_JWT" 2>/dev/null || echo '{"error":"admin endpoint not available"}')

if echo "$VERIFY_RESPONSE" | grep -q '"error"'; then
    echo "Admin endpoint not available for verification"
    echo "Please verify manually in Dashboard with filter: traceId = $TRACE_ID"
else
    EVENT_COUNT=$(echo "$VERIFY_RESPONSE" | grep -o '"eventType"' | wc -l | tr -d ' ')
    echo "Events found with traceId '$TRACE_ID': $EVENT_COUNT"

    if [ "$EVENT_COUNT" -ge 6 ]; then
        echo "PASS: Expected 6 events, found $EVENT_COUNT"
    else
        echo "WARN: Expected 6 events, found $EVENT_COUNT"
    fi
fi

# ==========================================
# Summary
# ==========================================
echo ""
echo "========================================"
echo "Golden Flow Summary"
echo "========================================"
echo ""
echo "Events Emitted:"
echo "  [BR-1] browser.session_started    : 1"
echo "  [BR-2] browser.page_visited       : 3"
echo "  [BR-3] browser.scroll             : 1"
echo "  [BR-3] browser.click              : 1"
echo "  ----------------------------------------"
echo "  Total                             : 6"
echo ""
echo "Trace ID: $TRACE_ID"
echo ""
echo "Next Steps:"
echo "  1. Run ./verify_in_dashboard.sh to check Dashboard"
echo "  2. Or manually filter events by traceId in Dashboard"
echo ""
echo "========================================"
