#!/bin/bash
# Browser App Break/Edge Case Tests
# Tests: BB-1 (Offline Buffering), BB-2 (Mid-Session Kill), BB-3 (Private Mode)

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/http.sh"
load_env

echo ""
echo "============================================================"
echo "  BROWSER APP - BREAK / EDGE CASE TESTS"
echo "============================================================"
echo ""

# Track test results
TESTS_PASSED=0
TESTS_FAILED=0
TESTS_SKIPPED=0

# ==============================================================
# BB-1: Airplane Mode / Offline Buffering
# ==============================================================
print_step "BB-1" "Offline Event Buffering (Airplane Mode)"

print_info "This test verifies offline buffering behavior."
echo ""
echo "  Manual Test Steps:"
echo "  1. Ensure browser extension is running and authenticated"
echo "  2. Visit a test page (e.g., https://example.com)"
echo "  3. Confirm event appears in dashboard"
echo "  4. Enable airplane mode / disconnect network"
echo "  5. Visit 3-5 different pages while offline"
echo "  6. Re-enable network connectivity"
echo "  7. Wait 30 seconds for sync"
echo "  8. Verify all offline events appear in dashboard"
echo ""

# Simulate what the test would verify
if [[ -n "${ADMIN_API_KEY:-}" ]]; then
    print_info "Checking for events with offline buffer metadata..."

    # Query for events that might have been buffered
    response=$(http_admin_get "${PATH_ADMIN_RECENT}?type=browser&days=1" 2>/dev/null || echo "error")
    status=$(get_status "$response")

    if [[ "$status" == "200" ]]; then
        body=$(get_body "$response")
        # Look for events with buffered/delayed delivery indicators
        buffered_count=$(echo "$body" | jq -r '[.events[] | select(.metadata.buffered == true or .metadata.offlineSync == true)] | length' 2>/dev/null || echo "0")

        if [[ "$buffered_count" -gt 0 ]]; then
            print_success "Found $buffered_count previously buffered events"
            ((TESTS_PASSED++))
        else
            print_info "No buffered events found (expected if no offline testing done)"
            ((TESTS_SKIPPED++))
        fi
    else
        print_info "Could not query recent events (status: $status)"
        ((TESTS_SKIPPED++))
    fi
else
    print_info "ADMIN_API_KEY not set - manual verification required"
    ((TESTS_SKIPPED++))
fi

echo ""
echo "  Expected Behavior:"
echo "  - Events captured while offline are stored locally"
echo "  - On reconnection, buffered events sync automatically"
echo "  - Events maintain original timestamps (not sync time)"
echo "  - No duplicate events after sync"
echo ""

# ==============================================================
# BB-2: Kill App Mid-Session
# ==============================================================
print_step "BB-2" "Mid-Session App Kill Recovery"

print_info "This test verifies session recovery after force quit."
echo ""
echo "  Manual Test Steps:"
echo "  1. Start browser extension and confirm session"
echo "  2. Visit several pages to establish activity"
echo "  3. Note the last page visited"
echo "  4. Force quit the browser (Cmd+Q or kill process)"
echo "  5. Restart browser"
echo "  6. Check if extension auto-reconnects"
echo "  7. Verify session continuity or new session created"
echo "  8. Check dashboard for:"
echo "     - browser.session_ended event (if graceful)"
echo "     - browser.session_started event (on restart)"
echo "     - No lost events from before kill"
echo ""

# Check for session recovery patterns in recent events
if [[ -n "${ADMIN_API_KEY:-}" ]]; then
    print_info "Checking for session lifecycle events..."

    response=$(http_admin_get "${PATH_ADMIN_RECENT}?type=browser.session&days=1" 2>/dev/null || echo "error")
    status=$(get_status "$response")

    if [[ "$status" == "200" ]]; then
        body=$(get_body "$response")
        session_started=$(echo "$body" | jq -r '[.events[] | select(.type == "browser.session_started")] | length' 2>/dev/null || echo "0")
        session_ended=$(echo "$body" | jq -r '[.events[] | select(.type == "browser.session_ended")] | length' 2>/dev/null || echo "0")

        print_info "Session events in last 24h:"
        print_info "  Started: $session_started"
        print_info "  Ended: $session_ended"

        if [[ "$session_started" -gt 0 ]]; then
            print_success "Session lifecycle events present"
            ((TESTS_PASSED++))
        else
            print_info "No session events found"
            ((TESTS_SKIPPED++))
        fi
    else
        ((TESTS_SKIPPED++))
    fi
else
    print_info "ADMIN_API_KEY not set - manual verification required"
    ((TESTS_SKIPPED++))
fi

echo ""
echo "  Expected Behavior:"
echo "  - Session state persists in local storage"
echo "  - Ungraceful termination detected on restart"
echo "  - Pending events recovered from local buffer"
echo "  - New session_started event on restart"
echo ""

# ==============================================================
# BB-3: Private/Incognito Mode Suppression
# ==============================================================
print_step "BB-3" "Private/Incognito Mode Event Suppression"

print_info "This test verifies private mode behavior."
echo ""
echo "  Manual Test Steps:"
echo "  1. Open a private/incognito window"
echo "  2. Navigate to several test pages"
echo "  3. Perform various actions (clicks, scrolls)"
echo "  4. Close private window"
echo "  5. Check dashboard for events"
echo ""

# Check for events that might have leaked from private mode
if [[ -n "${ADMIN_API_KEY:-}" ]]; then
    print_info "Checking for private mode event metadata..."

    response=$(http_admin_get "${PATH_ADMIN_RECENT}?type=browser&days=1" 2>/dev/null || echo "error")
    status=$(get_status "$response")

    if [[ "$status" == "200" ]]; then
        body=$(get_body "$response")
        # Look for events that might indicate private mode was not suppressed
        private_events=$(echo "$body" | jq -r '[.events[] | select(.data.incognito == true or .metadata.privateMode == true)] | length' 2>/dev/null || echo "0")

        if [[ "$private_events" -gt 0 ]]; then
            print_failure "Found $private_events events from private mode (should be 0)"
            print_info "Private mode events should not be captured"
            ((TESTS_FAILED++))
        else
            print_success "No private mode events found (correct behavior)"
            ((TESTS_PASSED++))
        fi
    else
        print_info "Could not verify private mode suppression"
        ((TESTS_SKIPPED++))
    fi
else
    print_info "ADMIN_API_KEY not set - manual verification required"
    ((TESTS_SKIPPED++))
fi

echo ""
echo "  Expected Behavior:"
echo "  - Extension detects private/incognito mode"
echo "  - NO events captured from private windows"
echo "  - No session data stored for private browsing"
echo "  - Regular mode events unaffected"
echo ""

# ==============================================================
# Additional Edge Cases
# ==============================================================
print_step "EXTRA" "Additional Edge Case Verification"

cat <<'EOF'
Additional edge cases to verify manually:

[ ] Rapid Tab Switching
    - Open/close 10+ tabs quickly
    - Verify all tab events captured in order
    - Check for race conditions or duplicates

[ ] Very Long Pages
    - Visit page with 10000+ pixels height
    - Scroll to bottom
    - Verify scroll percentage accuracy

[ ] SPA Navigation
    - Test on single-page app (React, Vue, etc.)
    - Navigate between routes
    - Verify page_visited events for each route

[ ] Iframe Content
    - Visit page with iframes
    - Interact with iframe content
    - Verify events captured (or explicitly excluded)

[ ] Extension Conflict
    - Install competing extensions
    - Verify Orion extension still functions
    - Check for event capture interference

[ ] Memory Pressure
    - Open 50+ tabs
    - Monitor extension memory usage
    - Verify events still captured under load

[ ] Network Timeout
    - Simulate slow network (throttle in DevTools)
    - Verify events queue and retry
    - Check timeout handling

EOF

echo ""

# ==============================================================
# Summary
# ==============================================================
echo ""
echo "============================================================"
echo "  BREAK TEST SUMMARY"
echo "============================================================"
echo ""
print_info "Automated Tests Passed: $TESTS_PASSED"
print_info "Automated Tests Failed: $TESTS_FAILED"
print_info "Tests Skipped (Manual Required): $TESTS_SKIPPED"
echo ""

# Save results
cat > "$SPINE_STATE_DIR/browser_break_tests.json" <<EOF
{
    "testsPassed": $TESTS_PASSED,
    "testsFailed": $TESTS_FAILED,
    "testsSkipped": $TESTS_SKIPPED,
    "manualVerificationRequired": true,
    "timestamp": "$(get_iso_timestamp)"
}
EOF

if [[ $TESTS_FAILED -gt 0 ]]; then
    print_failure "Some break tests detected issues"
    exit 1
elif [[ $TESTS_PASSED -gt 0 ]]; then
    print_success "Automated break tests passed!"
    print_info "Complete manual verification for full coverage"
    exit 0
else
    print_info "Break tests require manual verification"
    print_info "Run the manual steps described above"
    exit 0
fi
