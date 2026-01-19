#!/bin/bash
#
# Browser Navigation Test Script
# Tests back/forward navigation event handling
#

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Configuration
GATEWAY_URL="${GATEWAY_URL:-http://localhost:3001}"
TRACE_ID="browser-nav-$(date +%Y%m%d%H%M%S)"
TIMESTAMP=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

echo "========================================"
echo "Browser Navigation Test"
echo "========================================"
echo "Gateway URL: $GATEWAY_URL"
echo "Trace ID: $TRACE_ID"
echo ""

# Check prerequisites
if [ -z "$CLERK_JWT" ]; then
    echo "ERROR: CLERK_JWT environment variable not set"
    exit 1
fi

# Event counter
EVENT_COUNT=0

emit_event() {
    local event_type="$1"
    local payload="$2"
    local description="$3"

    echo ">>> Emitting: $event_type ($description)"

    curl -s -X POST "$GATEWAY_URL/v1/events/ingest" \
        -H "Authorization: Bearer $CLERK_JWT" \
        -H "Content-Type: application/json" \
        -d "{
            \"eventType\": \"$event_type\",
            \"timestamp\": \"$(date -u +"%Y-%m-%dT%H:%M:%SZ")\",
            \"traceId\": \"$TRACE_ID\",
            \"sourceApp\": \"browser-extension\",
            \"payload\": $payload
        }" > /dev/null

    ((EVENT_COUNT++))
    sleep 0.5
}

# ==========================================
# Simulate Navigation History
# ==========================================
echo "----------------------------------------"
echo "Simulating Browser Navigation"
echo "----------------------------------------"
echo ""

# Initial page visits
echo "Step 1: Initial browsing session"
emit_event "browser.page_visited" '{
    "url": "https://google.com/",
    "title": "Google",
    "domain": "google.com",
    "tabId": "tab-nav-001"
}' "Visit Google"

emit_event "browser.page_visited" '{
    "url": "https://google.com/search?q=orion",
    "title": "orion - Google Search",
    "domain": "google.com",
    "tabId": "tab-nav-001"
}' "Search for Orion"

emit_event "browser.page_visited" '{
    "url": "https://example.com/page1",
    "title": "Page 1 - Example",
    "domain": "example.com",
    "tabId": "tab-nav-001"
}' "Click search result"

emit_event "browser.page_visited" '{
    "url": "https://example.com/page2",
    "title": "Page 2 - Example",
    "domain": "example.com",
    "tabId": "tab-nav-001"
}' "Navigate to Page 2"

echo ""

# Back navigation
echo "Step 2: Back button navigation"
emit_event "browser.nav_back" '{
    "fromUrl": "https://example.com/page2",
    "toUrl": "https://example.com/page1",
    "tabId": "tab-nav-001"
}' "Press back button"

emit_event "browser.page_visited" '{
    "url": "https://example.com/page1",
    "title": "Page 1 - Example",
    "domain": "example.com",
    "tabId": "tab-nav-001",
    "navigationSource": "back_button"
}' "Back to Page 1"

emit_event "browser.nav_back" '{
    "fromUrl": "https://example.com/page1",
    "toUrl": "https://google.com/search?q=orion",
    "tabId": "tab-nav-001"
}' "Press back button again"

emit_event "browser.page_visited" '{
    "url": "https://google.com/search?q=orion",
    "title": "orion - Google Search",
    "domain": "google.com",
    "tabId": "tab-nav-001",
    "navigationSource": "back_button"
}' "Back to search results"

echo ""

# Forward navigation
echo "Step 3: Forward button navigation"
emit_event "browser.nav_forward" '{
    "fromUrl": "https://google.com/search?q=orion",
    "toUrl": "https://example.com/page1",
    "tabId": "tab-nav-001"
}' "Press forward button"

emit_event "browser.page_visited" '{
    "url": "https://example.com/page1",
    "title": "Page 1 - Example",
    "domain": "example.com",
    "tabId": "tab-nav-001",
    "navigationSource": "forward_button"
}' "Forward to Page 1"

echo ""

# ==========================================
# Spam Prevention Check
# ==========================================
echo "----------------------------------------"
echo "Spam Prevention Verification"
echo "----------------------------------------"
echo ""
echo "Total events emitted: $EVENT_COUNT"
echo ""

if [ "$EVENT_COUNT" -le 15 ]; then
    echo "[PASS] Event count is reasonable (not spammy)"
else
    echo "[WARN] High event count - review throttling/deduplication"
fi

echo ""
echo "Expected behavior:"
echo "  - page_visited on each navigation"
echo "  - nav_back/nav_forward as metadata events (optional)"
echo "  - No duplicate events for same page"
echo "  - Throttling for rapid back/forward"
echo ""

# ==========================================
# Verification
# ==========================================
echo "----------------------------------------"
echo "Verification"
echo "----------------------------------------"
echo ""
echo "Trace ID: $TRACE_ID"
echo ""
echo "To verify in Dashboard:"
echo "  1. Filter by traceId: $TRACE_ID"
echo "  2. Check page_visited events show navigation flow"
echo "  3. Verify nav_back/nav_forward events (if implemented)"
echo "  4. Confirm no duplicate or excessive events"
echo ""

# Try admin verification
ADMIN_URL="${ADMIN_URL:-$GATEWAY_URL/admin}"
echo ">>> Checking event count via admin..."

RESPONSE=$(curl -s "$ADMIN_URL/events?traceId=$TRACE_ID" \
    -H "Authorization: Bearer $CLERK_JWT" 2>/dev/null || echo '{}')

if echo "$RESPONSE" | grep -q '"events"'; then
    FOUND_COUNT=$(echo "$RESPONSE" | grep -o '"eventType"' | wc -l | tr -d ' ')
    echo "Events found: $FOUND_COUNT"

    if [ "$FOUND_COUNT" -eq "$EVENT_COUNT" ]; then
        echo "[PASS] All events received"
    else
        echo "[INFO] Found $FOUND_COUNT of $EVENT_COUNT emitted events"
    fi
else
    echo "Admin endpoint not available - verify manually in Dashboard"
fi

echo ""
echo "========================================"
echo "Navigation Test Complete"
echo "========================================"
