#!/bin/bash
# Browser App Event Tests
# Tests all browser event types (BE-1 through BE-7)

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/http.sh"
load_env

echo ""
echo "============================================================"
echo "  BROWSER APP - EVENT TYPE TESTS"
echo "============================================================"
echo ""

# Check prerequisites
if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - cannot test event ingestion"
    exit 1
fi

# Track test results
TESTS_PASSED=0
TESTS_FAILED=0
declare -a INGESTED_EVENTS=()

# Helper function to ingest and verify an event
ingest_event() {
    local test_id="$1"
    local event_type="$2"
    local event_data="$3"

    print_info "Ingesting $event_type..."

    local event_id
    event_id=$(generate_uuid)
    local timestamp
    timestamp=$(get_iso_timestamp)

    local request_body
    request_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${event_id}",
            "type": "${event_type}",
            "category": "browsing",
            "timestamp": "${timestamp}",
            "source": "browser-app-test",
            "data": ${event_data},
            "metadata": {
                "testRun": true,
                "testId": "${test_id}"
            }
        }
    ]
}
EOF
    )

    local response
    response=$(http_post "$PATH_EVENTS_INGEST" "$request_body")
    local status
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
        print_success "$event_type ingested (ID: $event_id)"
        store_event_id "browser" "$event_id"
        INGESTED_EVENTS+=("$event_id:$event_type")
        return 0
    else
        print_failure "$event_type ingestion failed (status: $status)"
        return 1
    fi
}

# ==============================================================
# BE-1: browser.session_started
# ==============================================================
print_step "BE-1" "browser.session_started"

session_data=$(cat <<'EOF'
{
    "sessionId": "test-session-12345",
    "browserInfo": {
        "name": "Chrome",
        "version": "120.0.0",
        "userAgent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)"
    },
    "deviceType": "desktop",
    "screenResolution": "1920x1080"
}
EOF
)

if ingest_event "BE-1" "browser.session_started" "$session_data"; then
    ((TESTS_PASSED++))
else
    ((TESTS_FAILED++))
fi

# ==============================================================
# BE-2: browser.page_visited
# ==============================================================
print_step "BE-2" "browser.page_visited"

page_visited_data=$(cat <<'EOF'
{
    "url": "https://docs.example.com/api-reference",
    "title": "API Reference - Example Docs",
    "referrer": "https://google.com/search?q=example+api",
    "visitTime": "2024-01-15T10:30:00Z",
    "visitDuration": 180,
    "browserName": "Chrome",
    "deviceType": "desktop",
    "tabId": "tab-001"
}
EOF
)

if ingest_event "BE-2" "browser.page_visited" "$page_visited_data"; then
    ((TESTS_PASSED++))
else
    ((TESTS_FAILED++))
fi

# ==============================================================
# BE-3: browser.scroll
# ==============================================================
print_step "BE-3" "browser.scroll"

scroll_data=$(cat <<'EOF'
{
    "url": "https://docs.example.com/api-reference",
    "scrollPercent": 75,
    "scrollPosition": 2400,
    "pageHeight": 3200,
    "viewportHeight": 800,
    "direction": "down",
    "tabId": "tab-001"
}
EOF
)

if ingest_event "BE-3" "browser.scroll" "$scroll_data"; then
    ((TESTS_PASSED++))
else
    ((TESTS_FAILED++))
fi

# ==============================================================
# BE-4: browser.click
# ==============================================================
print_step "BE-4" "browser.click"

click_data=$(cat <<'EOF'
{
    "url": "https://docs.example.com/api-reference",
    "elementType": "button",
    "targetText": "Copy Code",
    "elementId": "copy-btn-123",
    "elementClass": "btn btn-primary",
    "coordinates": {
        "x": 450,
        "y": 320
    },
    "tabId": "tab-001"
}
EOF
)

if ingest_event "BE-4" "browser.click" "$click_data"; then
    ((TESTS_PASSED++))
else
    ((TESTS_FAILED++))
fi

# ==============================================================
# BE-5: browser.tab_created / browser.tab_closed
# ==============================================================
print_step "BE-5" "browser.tab_created / browser.tab_closed"

tab_created_data=$(cat <<'EOF'
{
    "tabId": "tab-002",
    "url": "https://github.com/example/repo",
    "openerTabId": "tab-001",
    "windowId": "window-001",
    "index": 2
}
EOF
)

if ingest_event "BE-5a" "browser.tab_created" "$tab_created_data"; then
    ((TESTS_PASSED++))
else
    ((TESTS_FAILED++))
fi

tab_closed_data=$(cat <<'EOF'
{
    "tabId": "tab-002",
    "closedUrl": "https://github.com/example/repo",
    "closedTitle": "example/repo - GitHub",
    "sessionDuration": 45,
    "windowId": "window-001"
}
EOF
)

if ingest_event "BE-5b" "browser.tab_closed" "$tab_closed_data"; then
    ((TESTS_PASSED++))
else
    ((TESTS_FAILED++))
fi

# ==============================================================
# BE-6: browser.sensitive_input_detected
# ==============================================================
print_step "BE-6" "browser.sensitive_input_detected"

sensitive_input_data=$(cat <<'EOF'
{
    "url": "https://bank.example.com/login",
    "inputType": "password",
    "fieldName": "password",
    "formAction": "/api/auth/login",
    "pageTitle": "Login - Example Bank",
    "tabId": "tab-003"
}
EOF
)

if ingest_event "BE-6" "browser.sensitive_input_detected" "$sensitive_input_data"; then
    ((TESTS_PASSED++))
else
    ((TESTS_FAILED++))
fi

# ==============================================================
# BE-7: browser.snapshot_uploaded
# ==============================================================
print_step "BE-7" "browser.snapshot_uploaded"

snapshot_data=$(cat <<'EOF'
{
    "snapshotId": "snapshot-abc123",
    "blobUrl": "https://storage.orion.app/blobs/snapshot-abc123.png",
    "pageUrl": "https://docs.example.com/api-reference",
    "pageTitle": "API Reference - Example Docs",
    "snapshotType": "full_page",
    "dimensions": {
        "width": 1920,
        "height": 3200
    },
    "fileSizeBytes": 245678,
    "tabId": "tab-001"
}
EOF
)

if ingest_event "BE-7" "browser.snapshot_uploaded" "$snapshot_data"; then
    ((TESTS_PASSED++))
else
    ((TESTS_FAILED++))
fi

# ==============================================================
# Verify Events via Admin Endpoint (if available)
# ==============================================================
echo ""
print_step "VERIFY" "Admin Endpoint Verification"

if [[ -n "${ADMIN_API_KEY:-}" ]]; then
    print_info "Waiting 3 seconds for event processing..."
    sleep 3

    verified=0
    for event_entry in "${INGESTED_EVENTS[@]}"; do
        event_id="${event_entry%%:*}"
        event_type="${event_entry##*:}"

        admin_response=$(http_admin_get "${PATH_ADMIN_DELIVERY}?eventId=${event_id}" 2>/dev/null || echo "error")
        admin_status=$(get_status "$admin_response")

        if [[ "$admin_status" == "200" ]]; then
            print_success "Verified: $event_type ($event_id)"
            ((verified++))
        elif [[ "$admin_status" == "404" ]]; then
            print_info "Processing: $event_type ($event_id)"
        else
            print_failure "Failed: $event_type ($event_id) - status $admin_status"
        fi
    done

    print_info "Verified $verified/${#INGESTED_EVENTS[@]} events in delivery system"
else
    print_info "ADMIN_API_KEY not set - skipping admin verification"
fi

# ==============================================================
# Summary
# ==============================================================
echo ""
echo "============================================================"
echo "  EVENT TYPE TEST SUMMARY"
echo "============================================================"
echo ""
print_info "Tests Passed: $TESTS_PASSED"
print_info "Tests Failed: $TESTS_FAILED"
print_info "Events Ingested: ${#INGESTED_EVENTS[@]}"
echo ""

# Save results
cat > "$SPINE_STATE_DIR/browser_event_tests.json" <<EOF
{
    "testsPasssed": $TESTS_PASSED,
    "testsFailed": $TESTS_FAILED,
    "eventsIngested": ${#INGESTED_EVENTS[@]},
    "timestamp": "$(get_iso_timestamp)"
}
EOF

if [[ $TESTS_FAILED -eq 0 ]]; then
    print_success "All browser event tests passed!"
    exit 0
else
    print_failure "Some browser event tests failed"
    exit 1
fi
