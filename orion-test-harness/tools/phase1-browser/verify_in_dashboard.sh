#!/bin/bash
#
# Dashboard Verification Script for Browser Events
# Verifies browser events are visible and correct in Orion Dashboard
#

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Configuration
GATEWAY_URL="${GATEWAY_URL:-http://localhost:3001}"
ADMIN_URL="${ADMIN_URL:-$GATEWAY_URL/admin}"
TRACE_ID="${1:-browser-test-$(date +%Y%m%d)}"

echo "========================================"
echo "Dashboard Verification - Browser Events"
echo "========================================"
echo "Admin URL: $ADMIN_URL"
echo "Trace ID: $TRACE_ID"
echo ""

# Check prerequisites
if [ -z "$CLERK_JWT" ]; then
    echo "ERROR: CLERK_JWT environment variable not set"
    exit 1
fi

# Counters for pass/fail
PASS_COUNT=0
FAIL_COUNT=0
WARN_COUNT=0

check_pass() {
    echo "  [PASS] $1"
    ((PASS_COUNT++))
}

check_fail() {
    echo "  [FAIL] $1"
    ((FAIL_COUNT++))
}

check_warn() {
    echo "  [WARN] $1"
    ((WARN_COUNT++))
}

# ==========================================
# Fetch Events
# ==========================================
echo ">>> Fetching browser events..."
echo ""

# Try to fetch events with browser.* filter
BROWSER_EVENTS=$(curl -s "$ADMIN_URL/events?eventTypePrefix=browser.&limit=100" \
    -H "Authorization: Bearer $CLERK_JWT" 2>/dev/null || echo '{"events":[]}')

# Try to fetch events by trace ID
TRACE_EVENTS=$(curl -s "$ADMIN_URL/events?traceId=$TRACE_ID&limit=100" \
    -H "Authorization: Bearer $CLERK_JWT" 2>/dev/null || echo '{"events":[]}')

# ==========================================
# Check Event Types Present
# ==========================================
echo "----------------------------------------"
echo "Checking Event Types"
echo "----------------------------------------"

# Check for session_started
if echo "$BROWSER_EVENTS" | grep -q '"browser.session_started"'; then
    check_pass "browser.session_started found"
else
    check_fail "browser.session_started NOT found"
fi

# Check for page_visited
PAGE_VISITED_COUNT=$(echo "$BROWSER_EVENTS" | grep -o '"browser.page_visited"' | wc -l | tr -d ' ')
if [ "$PAGE_VISITED_COUNT" -ge 3 ]; then
    check_pass "browser.page_visited found ($PAGE_VISITED_COUNT events, expected >= 3)"
elif [ "$PAGE_VISITED_COUNT" -ge 1 ]; then
    check_warn "browser.page_visited found ($PAGE_VISITED_COUNT events, expected >= 3)"
else
    check_fail "browser.page_visited NOT found"
fi

# Check for scroll
if echo "$BROWSER_EVENTS" | grep -q '"browser.scroll"'; then
    check_pass "browser.scroll found"
else
    check_warn "browser.scroll not found (may not be implemented)"
fi

# Check for click
if echo "$BROWSER_EVENTS" | grep -q '"browser.click"'; then
    check_pass "browser.click found"
else
    check_warn "browser.click not found (may not be implemented)"
fi

echo ""

# ==========================================
# Verify page_visited Details
# ==========================================
echo "----------------------------------------"
echo "Verifying page_visited Event Details"
echo "----------------------------------------"

# Check for expected URLs
EXPECTED_URLS=("example.com" "wikipedia.org" "apple.com")

for url in "${EXPECTED_URLS[@]}"; do
    if echo "$BROWSER_EVENTS" | grep -q "$url"; then
        check_pass "Found page visit for $url"
    else
        check_warn "Did not find page visit for $url"
    fi
done

echo ""

# ==========================================
# Verify Event Structure
# ==========================================
echo "----------------------------------------"
echo "Verifying Event Structure"
echo "----------------------------------------"

# Check for timestamp field
if echo "$BROWSER_EVENTS" | grep -q '"timestamp"'; then
    check_pass "Events have timestamp field"
else
    check_fail "Events missing timestamp field"
fi

# Check for sourceApp field
if echo "$BROWSER_EVENTS" | grep -q '"sourceApp"'; then
    check_pass "Events have sourceApp field"
else
    check_warn "Events missing sourceApp field"
fi

# Check for payload field
if echo "$BROWSER_EVENTS" | grep -q '"payload"'; then
    check_pass "Events have payload field"
else
    check_fail "Events missing payload field"
fi

echo ""

# ==========================================
# Trace ID Verification
# ==========================================
echo "----------------------------------------"
echo "Trace ID Verification: $TRACE_ID"
echo "----------------------------------------"

TRACE_COUNT=$(echo "$TRACE_EVENTS" | grep -o '"eventType"' | wc -l | tr -d ' ')
echo "Events with trace ID '$TRACE_ID': $TRACE_COUNT"

if [ "$TRACE_COUNT" -ge 6 ]; then
    check_pass "Found expected events for golden flow (>= 6)"
elif [ "$TRACE_COUNT" -ge 1 ]; then
    check_warn "Found some events ($TRACE_COUNT), expected >= 6 for golden flow"
else
    echo "  [INFO] No events found with this trace ID (may be from manual testing)"
fi

echo ""

# ==========================================
# Manual Verification Checklist
# ==========================================
echo "----------------------------------------"
echo "Manual Verification Checklist"
echo "----------------------------------------"
echo ""
echo "Please verify in Dashboard UI:"
echo ""
echo "  1. [ ] Filter events by: eventType startsWith 'browser.'"
echo "  2. [ ] Confirm browser.session_started event exists"
echo "  3. [ ] Confirm 3x browser.page_visited events exist"
echo "  4. [ ] Confirm browser.scroll event exists (if implemented)"
echo "  5. [ ] Confirm browser.click event exists (if implemented)"
echo ""
echo "  For each page_visited event:"
echo "  6. [ ] Click to expand event details"
echo "  7. [ ] Verify 'url' field contains full URL"
echo "  8. [ ] Verify 'timestamp' is correct (ISO8601 format)"
echo "  9. [ ] Verify 'sourceApp' identifies browser extension"
echo ""

# ==========================================
# Summary
# ==========================================
echo "========================================"
echo "Verification Summary"
echo "========================================"
echo ""
echo "  PASSED: $PASS_COUNT"
echo "  FAILED: $FAIL_COUNT"
echo "  WARNINGS: $WARN_COUNT"
echo ""

if [ "$FAIL_COUNT" -eq 0 ]; then
    if [ "$WARN_COUNT" -eq 0 ]; then
        echo "Result: ALL CHECKS PASSED"
        exit 0
    else
        echo "Result: PASSED WITH WARNINGS"
        echo "Review warnings above and verify manually if needed."
        exit 0
    fi
else
    echo "Result: FAILED"
    echo "Please investigate failures above."
    echo ""
    echo "Troubleshooting:"
    echo "  1. Run ./triage.sh for diagnostic info"
    echo "  2. Check browser extension is running"
    echo "  3. Verify GATEWAY_URL is correct"
    echo "  4. Ensure events were emitted (run golden_flow.sh)"
    exit 1
fi
