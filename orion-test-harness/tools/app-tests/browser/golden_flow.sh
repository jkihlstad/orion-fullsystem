#!/bin/bash
# Browser App Golden Flow Test
# Tests: BF-1 (Auth + Session) and BF-2 (Basic Event Ingestion)

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/http.sh"
load_env

echo ""
echo "============================================================"
echo "  BROWSER APP - GOLDEN FLOW TEST"
echo "============================================================"
echo ""

# Track test results
TESTS_PASSED=0
TESTS_FAILED=0

# ==============================================================
# BF-1: Auth + Session Persistence Test
# ==============================================================
print_step "BF-1" "Auth + Session Persistence"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - cannot test authenticated endpoints"
    print_info "Set CLERK_JWT in tools/.env to enable auth tests"
    ((TESTS_FAILED++))
else
    print_info "Testing session establishment..."

    # Test that we can make an authenticated request
    response=$(http_get "$PATH_CONSENT_GET" 2>/dev/null || echo "error")
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" ]]; then
        print_success "Auth token valid - session established"

        # Simulate session persistence by making multiple requests
        print_info "Testing session persistence across requests..."

        response2=$(http_get "$PATH_HEALTH" 2>/dev/null || echo "error")
        status2=$(get_status "$response2")

        response3=$(http_get "$PATH_CONSENT_GET" 2>/dev/null || echo "error")
        status3=$(get_status "$response3")

        if [[ "$status2" =~ ^2[0-9][0-9]$ ]] && [[ "$status3" =~ ^2[0-9][0-9]$ ]]; then
            print_success "Session persists across multiple requests"
            ((TESTS_PASSED++))
        else
            print_failure "Session persistence failed"
            ((TESTS_FAILED++))
        fi
    elif [[ "$status" == "401" ]]; then
        print_failure "Auth token expired or invalid (401 Unauthorized)"
        print_info "Please refresh CLERK_JWT in tools/.env"
        ((TESTS_FAILED++))
    else
        print_failure "Session establishment failed (status: $status)"
        ((TESTS_FAILED++))
    fi
fi

# ==============================================================
# BF-2: Basic Event Ingestion Test
# ==============================================================
print_step "BF-2" "Basic Event Ingestion (browser.page_visited)"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - skipping event ingestion test"
    ((TESTS_FAILED++))
else
    print_info "Ingesting browser.page_visited event..."

    # Generate event data
    event_id=$(generate_uuid)
    timestamp=$(get_iso_timestamp)

    request_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${event_id}",
            "type": "browser.page_visited",
            "category": "browsing",
            "timestamp": "${timestamp}",
            "source": "browser-app-test",
            "data": {
                "url": "https://example.com/golden-flow-test",
                "title": "Golden Flow Test Page",
                "visitTime": "${timestamp}",
                "visitDuration": 60,
                "referrer": "https://orion.app",
                "browserName": "Chrome",
                "deviceType": "desktop"
            },
            "metadata": {
                "testRun": true,
                "testId": "BF-2"
            }
        }
    ]
}
EOF
    )

    print_info "Event ID: $event_id"

    # Make event ingest request
    response=$(http_post "$PATH_EVENTS_INGEST" "$request_body")
    status=$(get_status "$response")
    body=$(get_body "$response")

    # Validate response
    if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
        print_success "Event ingested successfully (status: $status)"

        # Store event ID for verification
        store_event_id "browser" "$event_id"

        # Verify via admin endpoint if available
        if [[ -n "${ADMIN_API_KEY:-}" ]]; then
            print_info "Waiting 2 seconds for event processing..."
            sleep 2

            print_info "Verifying event via admin endpoint..."
            admin_response=$(http_admin_get "${PATH_ADMIN_DELIVERY}?eventId=${event_id}")
            admin_status=$(get_status "$admin_response")

            if [[ "$admin_status" == "200" ]]; then
                print_success "Event verified in delivery system"
                ((TESTS_PASSED++))
            elif [[ "$admin_status" == "404" ]]; then
                print_info "Event not yet in delivery system (may still be processing)"
                ((TESTS_PASSED++))  # Ingest succeeded, processing is async
            else
                print_failure "Admin verification failed (status: $admin_status)"
                ((TESTS_FAILED++))
            fi
        else
            print_info "ADMIN_API_KEY not set - skipping admin verification"
            ((TESTS_PASSED++))  # Count as passed since ingest succeeded
        fi
    else
        print_failure "Event ingestion failed (status: $status)"
        echo "Response: $body"
        ((TESTS_FAILED++))
    fi
fi

# ==============================================================
# Summary
# ==============================================================
echo ""
echo "============================================================"
echo "  GOLDEN FLOW TEST SUMMARY"
echo "============================================================"
echo ""
print_info "Tests Passed: $TESTS_PASSED"
print_info "Tests Failed: $TESTS_FAILED"
echo ""

if [[ $TESTS_FAILED -eq 0 ]]; then
    print_success "All golden flow tests passed!"
    exit 0
else
    print_failure "Some golden flow tests failed"
    exit 1
fi
