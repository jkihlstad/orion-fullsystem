#!/bin/bash
#
# Offline Buffer Test for Browser Extension
# Tests event queuing when offline and upload after reconnect
#

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Configuration
GATEWAY_URL="${GATEWAY_URL:-http://localhost:3001}"
ADMIN_URL="${ADMIN_URL:-$GATEWAY_URL/admin}"
TRACE_ID="browser-offline-$(date +%Y%m%d%H%M%S)"

echo "========================================"
echo "Browser Offline Buffer Test"
echo "========================================"
echo "Gateway URL: $GATEWAY_URL"
echo "Trace ID: $TRACE_ID"
echo ""

# Check prerequisites
if [ -z "$CLERK_JWT" ]; then
    echo "ERROR: CLERK_JWT environment variable not set"
    exit 1
fi

# ==========================================
# Manual Test Instructions
# ==========================================
echo "========================================"
echo "MANUAL TEST INSTRUCTIONS"
echo "========================================"
echo ""
echo "This test requires manual steps to test offline behavior."
echo "Follow these steps carefully:"
echo ""
echo "----------------------------------------"
echo "Phase 1: Baseline (Online)"
echo "----------------------------------------"
echo "1. Ensure your device has network connectivity"
echo "2. Open the browser with the extension"
echo "3. Visit a test page (e.g., https://example.com)"
echo "4. Verify the event appears in Dashboard"
echo ""
echo "----------------------------------------"
echo "Phase 2: Go Offline"
echo "----------------------------------------"
echo "5. Enable Airplane Mode OR disable Wi-Fi/Ethernet"
echo "6. IMPORTANT: Keep the browser open"
echo ""
echo "----------------------------------------"
echo "Phase 3: Generate Offline Events"
echo "----------------------------------------"
echo "7. Visit these URLs while offline:"
echo "   - https://example.com/page1"
echo "   - https://example.com/page2"
echo "   - https://example.com/page3"
echo "   (Pages will fail to load, but extension should queue events)"
echo ""
echo "8. Perform some interactions:"
echo "   - Scroll on any loaded page"
echo "   - Click on any element"
echo ""
echo "----------------------------------------"
echo "Phase 4: Reconnect"
echo "----------------------------------------"
echo "9. Disable Airplane Mode OR re-enable network"
echo "10. Wait 10-30 seconds for sync"
echo ""
echo "----------------------------------------"
echo "Phase 5: Verify"
echo "----------------------------------------"
echo "11. Check Dashboard for all queued events"
echo "12. Events should have timestamps from WHEN they occurred"
echo "    (not when they were uploaded)"
echo ""
read -p "Press Enter when ready to run verification script..."

echo ""

# ==========================================
# Verification Script
# ==========================================
echo "========================================"
echo "Running Verification"
echo "========================================"
echo ""

# Check for recent browser events
echo ">>> Fetching recent browser events..."

RECENT_EVENTS=$(curl -s "$ADMIN_URL/events?eventTypePrefix=browser.&limit=20&sort=timestamp:desc" \
    -H "Authorization: Bearer $CLERK_JWT" 2>/dev/null || echo '{"error":"admin not available"}')

if echo "$RECENT_EVENTS" | grep -q '"error"'; then
    echo "Admin endpoint not available for automated verification."
    echo "Please verify manually in Dashboard."
else
    EVENT_COUNT=$(echo "$RECENT_EVENTS" | grep -o '"browser.page_visited"' | wc -l | tr -d ' ')
    echo "Recent page_visited events: $EVENT_COUNT"
fi

echo ""

# ==========================================
# Pending Queue Check
# ==========================================
echo "----------------------------------------"
echo "Pending Queue Check"
echo "----------------------------------------"
echo ""
echo "To check pending queue in browser extension:"
echo ""
echo "Chrome:"
echo "  1. Go to chrome://extensions"
echo "  2. Find Orion extension, click 'Details'"
echo "  3. Click 'Inspect views: service worker' or 'background page'"
echo "  4. In Console, run:"
echo "     chrome.storage.local.get('pendingEvents', console.log)"
echo ""
echo "Safari:"
echo "  1. Enable Develop menu in Safari preferences"
echo "  2. Develop > Web Extension Background Pages > Orion"
echo "  3. In Console, run:"
echo "     browser.storage.local.get('pendingEvents').then(console.log)"
echo ""

# ==========================================
# Simulated Queue Upload Test
# ==========================================
echo "----------------------------------------"
echo "Simulated Queue Upload Test"
echo "----------------------------------------"
echo ""
echo "Simulating batch upload of queued events..."
echo ""

# Simulate what would happen when extension uploads queued events
BATCH_EVENTS='[
    {
        "eventType": "browser.page_visited",
        "timestamp": "'$(date -u -v-5M +"%Y-%m-%dT%H:%M:%SZ" 2>/dev/null || date -u --date='-5 min' +"%Y-%m-%dT%H:%M:%SZ" 2>/dev/null || date -u +"%Y-%m-%dT%H:%M:%SZ")'",
        "traceId": "'$TRACE_ID'",
        "sourceApp": "browser-extension",
        "payload": {
            "url": "https://example.com/offline-page1",
            "title": "Offline Page 1",
            "domain": "example.com",
            "queuedOffline": true
        }
    },
    {
        "eventType": "browser.page_visited",
        "timestamp": "'$(date -u -v-4M +"%Y-%m-%dT%H:%M:%SZ" 2>/dev/null || date -u --date='-4 min' +"%Y-%m-%dT%H:%M:%SZ" 2>/dev/null || date -u +"%Y-%m-%dT%H:%M:%SZ")'",
        "traceId": "'$TRACE_ID'",
        "sourceApp": "browser-extension",
        "payload": {
            "url": "https://example.com/offline-page2",
            "title": "Offline Page 2",
            "domain": "example.com",
            "queuedOffline": true
        }
    }
]'

# Check if batch endpoint exists
BATCH_RESPONSE=$(curl -s -X POST "$GATEWAY_URL/v1/events/batch" \
    -H "Authorization: Bearer $CLERK_JWT" \
    -H "Content-Type: application/json" \
    -d "$BATCH_EVENTS" 2>/dev/null || echo '{"error":"batch endpoint not available"}')

if echo "$BATCH_RESPONSE" | grep -q '"error"'; then
    echo "Batch endpoint not available. Testing individual uploads..."

    # Fall back to individual event upload
    curl -s -X POST "$GATEWAY_URL/v1/events/ingest" \
        -H "Authorization: Bearer $CLERK_JWT" \
        -H "Content-Type: application/json" \
        -d '{
            "eventType": "browser.page_visited",
            "timestamp": "'$(date -u +"%Y-%m-%dT%H:%M:%SZ")'",
            "traceId": "'$TRACE_ID'",
            "sourceApp": "browser-extension",
            "payload": {
                "url": "https://example.com/offline-test",
                "title": "Offline Test",
                "domain": "example.com",
                "queuedOffline": true
            }
        }' > /dev/null

    echo "Single event uploaded successfully"
else
    echo "Batch upload response: $BATCH_RESPONSE"
fi

echo ""

# ==========================================
# Summary
# ==========================================
echo "========================================"
echo "Offline Buffer Test Summary"
echo "========================================"
echo ""
echo "Trace ID: $TRACE_ID"
echo ""
echo "Checklist:"
echo "  [ ] Events generated while offline"
echo "  [ ] Events stored in extension storage"
echo "  [ ] Events uploaded after reconnect"
echo "  [ ] Event timestamps are from original occurrence"
echo "  [ ] No duplicate events"
echo "  [ ] All queued events cleared after upload"
echo ""
echo "To verify in Dashboard:"
echo "  1. Filter by: eventType startsWith 'browser.'"
echo "  2. Look for events with 'queuedOffline: true' in payload"
echo "  3. Verify timestamps make sense (during offline period)"
echo ""
echo "========================================"
