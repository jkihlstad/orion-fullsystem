#!/bin/bash
#
# Browser Tab Behavior Test Script
# Tests tab creation, switching, and closing events
#

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Configuration
GATEWAY_URL="${GATEWAY_URL:-http://localhost:3001}"
TRACE_ID="browser-tabs-$(date +%Y%m%d%H%M%S)"

echo "========================================"
echo "Browser Tab Behavior Test"
echo "========================================"
echo "Gateway URL: $GATEWAY_URL"
echo "Trace ID: $TRACE_ID"
echo ""

# Check prerequisites
if [ -z "$CLERK_JWT" ]; then
    echo "ERROR: CLERK_JWT environment variable not set"
    exit 1
fi

emit_event() {
    local event_type="$1"
    local payload="$2"
    local description="$3"

    echo ">>> Emitting: $event_type ($description)"

    local response
    response=$(curl -s -X POST "$GATEWAY_URL/v1/events/ingest" \
        -H "Authorization: Bearer $CLERK_JWT" \
        -H "Content-Type: application/json" \
        -d "{
            \"eventType\": \"$event_type\",
            \"timestamp\": \"$(date -u +"%Y-%m-%dT%H:%M:%SZ")\",
            \"traceId\": \"$TRACE_ID\",
            \"sourceApp\": \"browser-extension\",
            \"payload\": $payload
        }")

    # Check for success
    if echo "$response" | grep -q '"status"'; then
        echo "    OK"
    else
        echo "    Response: $response"
    fi

    sleep 0.5
}

# ==========================================
# Tab Creation Tests
# ==========================================
echo "----------------------------------------"
echo "Test 1: Tab Creation"
echo "----------------------------------------"
echo ""

# Create first tab (usually exists by default)
emit_event "browser.tab_created" '{
    "tabId": "tab-001",
    "windowId": "window-001",
    "index": 0,
    "active": true,
    "url": "chrome://newtab/",
    "title": "New Tab"
}' "Initial tab created"

# Open new tab
emit_event "browser.tab_created" '{
    "tabId": "tab-002",
    "windowId": "window-001",
    "index": 1,
    "active": true,
    "url": "chrome://newtab/",
    "title": "New Tab",
    "openerTabId": "tab-001"
}' "User opened new tab"

echo ""

# ==========================================
# Page Visit on New Tab
# ==========================================
echo "----------------------------------------"
echo "Test 2: Page Visit on New Tab"
echo "----------------------------------------"
echo ""

emit_event "browser.page_visited" '{
    "url": "https://github.com/",
    "title": "GitHub",
    "domain": "github.com",
    "tabId": "tab-002"
}' "Navigate in new tab"

# Open link in new tab (right-click > open in new tab)
emit_event "browser.tab_created" '{
    "tabId": "tab-003",
    "windowId": "window-001",
    "index": 2,
    "active": false,
    "url": "https://github.com/features",
    "title": "GitHub Features",
    "openerTabId": "tab-002"
}' "Link opened in new tab (background)"

emit_event "browser.page_visited" '{
    "url": "https://github.com/features",
    "title": "GitHub Features",
    "domain": "github.com",
    "tabId": "tab-003"
}' "Background tab loaded"

echo ""

# ==========================================
# Tab Switching
# ==========================================
echo "----------------------------------------"
echo "Test 3: Tab Switching"
echo "----------------------------------------"
echo ""

emit_event "browser.tab_activated" '{
    "tabId": "tab-003",
    "windowId": "window-001",
    "previousTabId": "tab-002"
}' "User switched to tab-003"

emit_event "browser.tab_activated" '{
    "tabId": "tab-001",
    "windowId": "window-001",
    "previousTabId": "tab-003"
}' "User switched back to tab-001"

echo ""

# ==========================================
# Tab Closing
# ==========================================
echo "----------------------------------------"
echo "Test 4: Tab Closing"
echo "----------------------------------------"
echo ""

emit_event "browser.tab_closed" '{
    "tabId": "tab-003",
    "windowId": "window-001",
    "url": "https://github.com/features",
    "title": "GitHub Features"
}' "User closed tab-003"

emit_event "browser.tab_closed" '{
    "tabId": "tab-002",
    "windowId": "window-001",
    "url": "https://github.com/",
    "title": "GitHub"
}' "User closed tab-002"

echo ""

# ==========================================
# Summary
# ==========================================
echo "========================================"
echo "Tab Test Summary"
echo "========================================"
echo ""
echo "Events emitted:"
echo "  browser.tab_created    : 3"
echo "  browser.page_visited   : 2"
echo "  browser.tab_activated  : 2"
echo "  browser.tab_closed     : 2"
echo "  --------------------------"
echo "  Total                  : 9"
echo ""
echo "Trace ID: $TRACE_ID"
echo ""

# ==========================================
# Verification Notes
# ==========================================
echo "----------------------------------------"
echo "Verification Notes"
echo "----------------------------------------"
echo ""
echo "Tab events may or may not be implemented in your extension."
echo "If implemented, verify in Dashboard:"
echo ""
echo "  1. [ ] browser.tab_created shows tabId and windowId"
echo "  2. [ ] browser.page_visited includes tabId"
echo "  3. [ ] browser.tab_activated shows tab switching"
echo "  4. [ ] browser.tab_closed includes final URL/title"
echo ""
echo "If NOT implemented:"
echo "  - Only browser.page_visited events may appear"
echo "  - Page visits should still include tabId"
echo "  - This is acceptable for Phase 1"
echo ""
echo "========================================"
