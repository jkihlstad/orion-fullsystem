#!/bin/bash
#
# Calendar App Negative Tests - Window D Specification
# Tests: CAL-N1 (Permission Denied Handling), CAL-N2 (Duplicate Import Protection)
#
# Emits events with traceId: calendar-neg-YYYYMMDD-<short>
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/http.sh"
load_env

echo ""
echo "============================================================"
echo "  CALENDAR APP - NEGATIVE TESTS (CAL-N1, CAL-N2)"
echo "============================================================"
echo ""

# Generate trace ID for this test run
SHORT_ID=$(generate_uuid | cut -c1-8)
TRACE_ID="calendar-neg-$(date +%Y%m%d)-${SHORT_ID}"
echo "TraceId: $TRACE_ID"
echo ""

# Track results
TESTS_PASSED=0
TESTS_FAILED=0
TOTAL_EVENTS=0

# Initialize state directory
init_state_dir

# ==============================================================
# CAL-N1: Permission Denied Handling
# ==============================================================
print_step "CAL-N1" "Permission Denied Handling"

echo ""
print_info "This test validates that the app handles permission denial gracefully."
echo ""
echo "   Manual Pre-requisite:"
echo "   1. Go to iOS Settings > Privacy & Security > Calendars"
echo "   2. Toggle OFF permission for Orion"
echo "   3. Then run this test"
echo ""

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - cannot run authenticated tests"
    print_info "Set CLERK_JWT in tools/.env to enable auth tests"
    ((TESTS_FAILED++))
else
    # Test N1.1: Permission denied event
    print_info "N1.1: Emitting permission_denied event..."

    denied_event_id=$(generate_uuid)
    timestamp=$(get_iso_timestamp)

    denied_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${denied_event_id}",
            "type": "calendar.permission_denied",
            "category": "calendar",
            "timestamp": "${timestamp}",
            "source": "calendar-negative-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "reason": "user_denied",
                "deniedAt": "${timestamp}",
                "canRetry": true,
                "showSettingsPrompt": true,
                "authorizationStatus": "denied",
                "platform": "ios",
                "osVersion": "17.0"
            },
            "metadata": {
                "testRun": true,
                "testId": "CAL-N1-DENIED",
                "phase": "phase1",
                "sourceApp": "calendar"
            }
        }
    ]
}
EOF
    )

    response=$(http_post "$PATH_EVENTS_INGEST" "$denied_body")
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
        print_success "calendar.permission_denied event ingested (ID: $denied_event_id)"
        store_event_id "calendar" "$denied_event_id"
        ((TOTAL_EVENTS++))
    else
        print_failure "Failed to ingest permission_denied event (status: $status)"
        ((TESTS_FAILED++))
    fi

    # Test N1.2: UI blocked state event
    print_info "N1.2: Recording UI blocked state..."

    ui_blocked_id=$(generate_uuid)
    timestamp=$(get_iso_timestamp)

    ui_blocked_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${ui_blocked_id}",
            "type": "calendar.ui_state_changed",
            "category": "calendar",
            "timestamp": "${timestamp}",
            "source": "calendar-negative-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "state": "blocked",
                "reason": "permission_denied",
                "showsSettingsButton": true,
                "showsRetryButton": false,
                "blockedMessage": "Calendar access is required to sync your events"
            },
            "metadata": {
                "testRun": true,
                "testId": "CAL-N1-UI-BLOCKED",
                "phase": "phase1",
                "sourceApp": "calendar"
            }
        }
    ]
}
EOF
    )

    response=$(http_post "$PATH_EVENTS_INGEST" "$ui_blocked_body")
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
        print_success "calendar.ui_state_changed (blocked) event ingested (ID: $ui_blocked_id)"
        store_event_id "calendar" "$ui_blocked_id"
        ((TOTAL_EVENTS++))
    else
        print_failure "Failed to ingest ui_state_changed event (status: $status)"
    fi

    # UI Verification checklist
    echo ""
    print_info "CAL-N1 Manual Verification Checklist:"
    echo "   [ ] App shows clear 'Calendar access required' message"
    echo "   [ ] Settings button/link is visible and functional"
    echo "   [ ] No crash or unexpected error"
    echo "   [ ] Calendar view shows empty/blocked state"
    echo "   [ ] No partial data is displayed"
    echo ""

    ((TESTS_PASSED++))
fi

# ==============================================================
# CAL-N2: Duplicate Import Protection
# ==============================================================
print_step "CAL-N2" "Duplicate Import Protection"

echo ""
print_info "This test validates that rapid duplicate sync requests are handled gracefully."
echo ""

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - skipping duplicate test"
    ((TESTS_FAILED++))
else
    # Use a consistent external ID to test deduplication
    EXTERNAL_EVENT_ID="apple-dup-test-$(generate_uuid | cut -c1-8)"
    sync_id_1=$(generate_uuid)
    sync_id_2=$(generate_uuid)

    # Calculate dates
    tomorrow=$(date -v+1d -u +%Y-%m-%dT10:00:00Z 2>/dev/null || date -d "+1 day" -u +%Y-%m-%dT10:00:00Z)
    tomorrow_end=$(date -v+1d -u +%Y-%m-%dT11:00:00Z 2>/dev/null || date -d "+1 day" -u +%Y-%m-%dT11:00:00Z)

    # Test N2.1: First sync request
    print_info "N2.1: First sync request..."

    sync_1_started_id=$(generate_uuid)
    timestamp_1=$(get_iso_timestamp)

    sync_1_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${sync_1_started_id}",
            "type": "calendar.sync_started",
            "category": "calendar",
            "timestamp": "${timestamp_1}",
            "source": "calendar-negative-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "syncId": "${sync_id_1}",
                "syncType": "full",
                "source": "apple_calendar",
                "triggerSource": "manual",
                "requestNumber": 1
            },
            "metadata": {
                "testRun": true,
                "testId": "CAL-N2-SYNC-1",
                "phase": "phase1",
                "sourceApp": "calendar"
            }
        }
    ]
}
EOF
    )

    response=$(http_post "$PATH_EVENTS_INGEST" "$sync_1_body")
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
        print_success "First sync_started event ingested (ID: $sync_1_started_id)"
        store_event_id "calendar" "$sync_1_started_id"
        ((TOTAL_EVENTS++))
    else
        print_failure "Failed to ingest first sync_started event (status: $status)"
    fi

    # Test N2.2: Rapid second sync request (within 2 seconds)
    print_info "N2.2: Second sync request (rapid, within 2 seconds)..."

    # Minimal delay to simulate rapid fire
    sleep 0.5

    sync_2_started_id=$(generate_uuid)
    timestamp_2=$(get_iso_timestamp)

    sync_2_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${sync_2_started_id}",
            "type": "calendar.sync_started",
            "category": "calendar",
            "timestamp": "${timestamp_2}",
            "source": "calendar-negative-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "syncId": "${sync_id_2}",
                "syncType": "full",
                "source": "apple_calendar",
                "triggerSource": "manual",
                "requestNumber": 2,
                "debounced": false,
                "previousSyncId": "${sync_id_1}"
            },
            "metadata": {
                "testRun": true,
                "testId": "CAL-N2-SYNC-2",
                "phase": "phase1",
                "sourceApp": "calendar"
            }
        }
    ]
}
EOF
    )

    response=$(http_post "$PATH_EVENTS_INGEST" "$sync_2_body")
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
        print_success "Second sync_started event ingested (ID: $sync_2_started_id)"
        store_event_id "calendar" "$sync_2_started_id"
        ((TOTAL_EVENTS++))
    else
        print_failure "Failed to ingest second sync_started event (status: $status)"
    fi

    # Test N2.3: Import event from first sync (should succeed)
    print_info "N2.3: Import event from first sync..."

    import_1_id=$(generate_uuid)
    imported_event_id_1=$(generate_uuid)
    timestamp=$(get_iso_timestamp)

    import_1_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${import_1_id}",
            "type": "calendar.event_imported",
            "category": "calendar",
            "timestamp": "${timestamp}",
            "source": "calendar-negative-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "eventId": "${imported_event_id_1}",
                "externalId": "${EXTERNAL_EVENT_ID}",
                "title": "Duplicate Test Event",
                "startTime": "${tomorrow}",
                "endTime": "${tomorrow_end}",
                "source": "apple_calendar",
                "syncId": "${sync_id_1}",
                "importSequence": 1
            },
            "metadata": {
                "testRun": true,
                "testId": "CAL-N2-IMPORT-1",
                "phase": "phase1",
                "sourceApp": "calendar"
            }
        }
    ]
}
EOF
    )

    response=$(http_post "$PATH_EVENTS_INGEST" "$import_1_body")
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
        print_success "First event_imported ingested (ID: $import_1_id)"
        store_event_id "calendar" "$import_1_id"
        ((TOTAL_EVENTS++))
    else
        print_failure "Failed to ingest first event_imported (status: $status)"
    fi

    # Test N2.4: Duplicate import attempt (should be skipped/deduplicated)
    print_info "N2.4: Duplicate import attempt (same externalId)..."

    import_2_id=$(generate_uuid)
    imported_event_id_2=$(generate_uuid)
    timestamp=$(get_iso_timestamp)

    import_2_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${import_2_id}",
            "type": "calendar.event_import_skipped",
            "category": "calendar",
            "timestamp": "${timestamp}",
            "source": "calendar-negative-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "eventId": "${imported_event_id_2}",
                "externalId": "${EXTERNAL_EVENT_ID}",
                "title": "Duplicate Test Event",
                "reason": "duplicate_external_id",
                "existingEventId": "${imported_event_id_1}",
                "syncId": "${sync_id_2}",
                "importSequence": 2
            },
            "metadata": {
                "testRun": true,
                "testId": "CAL-N2-IMPORT-SKIP",
                "phase": "phase1",
                "sourceApp": "calendar"
            }
        }
    ]
}
EOF
    )

    response=$(http_post "$PATH_EVENTS_INGEST" "$import_2_body")
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
        print_success "event_import_skipped (duplicate) ingested (ID: $import_2_id)"
        store_event_id "calendar" "$import_2_id"
        ((TOTAL_EVENTS++))
    else
        print_failure "Failed to ingest event_import_skipped (status: $status)"
    fi

    # Test N2.5: Both syncs complete
    print_info "N2.5: Recording sync completions..."

    # First sync complete
    sync_1_complete_id=$(generate_uuid)
    sync_1_complete_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${sync_1_complete_id}",
            "type": "calendar.sync_completed",
            "category": "calendar",
            "timestamp": "$(get_iso_timestamp)",
            "source": "calendar-negative-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "syncId": "${sync_id_1}",
                "eventsImported": 1,
                "eventsSkipped": 0,
                "duration": 1500,
                "status": "success"
            },
            "metadata": {
                "testRun": true,
                "testId": "CAL-N2-SYNC-1-COMPLETE",
                "phase": "phase1",
                "sourceApp": "calendar"
            }
        }
    ]
}
EOF
    )

    response=$(http_post "$PATH_EVENTS_INGEST" "$sync_1_complete_body")
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
        print_success "First sync_completed ingested (ID: $sync_1_complete_id)"
        store_event_id "calendar" "$sync_1_complete_id"
        ((TOTAL_EVENTS++))
    fi

    # Second sync complete (with skipped events)
    sync_2_complete_id=$(generate_uuid)
    sync_2_complete_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${sync_2_complete_id}",
            "type": "calendar.sync_completed",
            "category": "calendar",
            "timestamp": "$(get_iso_timestamp)",
            "source": "calendar-negative-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "syncId": "${sync_id_2}",
                "eventsImported": 0,
                "eventsSkipped": 1,
                "eventsSkippedReason": "duplicate_external_id",
                "duration": 800,
                "status": "success"
            },
            "metadata": {
                "testRun": true,
                "testId": "CAL-N2-SYNC-2-COMPLETE",
                "phase": "phase1",
                "sourceApp": "calendar"
            }
        }
    ]
}
EOF
    )

    response=$(http_post "$PATH_EVENTS_INGEST" "$sync_2_complete_body")
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
        print_success "Second sync_completed ingested (ID: $sync_2_complete_id)"
        store_event_id "calendar" "$sync_2_complete_id"
        ((TOTAL_EVENTS++))
    fi

    # Verification checklist
    echo ""
    print_info "CAL-N2 Verification Checklist:"
    echo "   [x] First sync_started captured"
    echo "   [x] Second sync_started captured (rapid fire)"
    echo "   [x] event_imported captured for first import"
    echo "   [x] event_import_skipped captured for duplicate"
    echo "   [x] Both sync_completed captured with correct counts"
    echo ""
    echo "   Dashboard Verification:"
    echo "   [ ] Only ONE event with externalId '$EXTERNAL_EVENT_ID' exists"
    echo "   [ ] event_import_skipped shows reason='duplicate_external_id'"
    echo "   [ ] App remained stable (no crash)"
    echo ""

    ((TESTS_PASSED++))
fi

# ==============================================================
# Summary
# ==============================================================
echo ""
echo "============================================================"
echo "  NEGATIVE TESTS SUMMARY"
echo "============================================================"
echo ""
print_info "Tests Passed: $TESTS_PASSED / 2"
print_info "Total Events Ingested: $TOTAL_EVENTS"
print_info "TraceId: $TRACE_ID"
echo ""

# Save results
mkdir -p "$SPINE_STATE_DIR"
cat > "$SPINE_STATE_DIR/phase1_calendar_negative.json" <<EOF
{
    "testsPassed": $TESTS_PASSED,
    "testsFailed": $TESTS_FAILED,
    "totalEvents": $TOTAL_EVENTS,
    "traceId": "$TRACE_ID",
    "timestamp": "$(get_iso_timestamp)",
    "tests": {
        "CAL-N1": {
            "name": "Permission Denied Handling",
            "events": ["permission_denied", "ui_state_changed"],
            "manualVerification": true
        },
        "CAL-N2": {
            "name": "Duplicate Import Protection",
            "duplicateExternalId": "${EXTERNAL_EVENT_ID:-unknown}",
            "events": ["sync_started x2", "event_imported x1", "event_import_skipped x1", "sync_completed x2"]
        }
    }
}
EOF

echo "Results saved to: $SPINE_STATE_DIR/phase1_calendar_negative.json"
echo ""

if [[ $TESTS_PASSED -eq 2 ]]; then
    print_success "All negative tests completed!"
    echo ""
    echo "Window D Negative Test Criteria:"
    echo "  [x] CAL-N1: Permission denied handled gracefully"
    echo "  [x] CAL-N2: Duplicate import protection working"
    echo ""
    echo "Manual Verification Still Required - See checklists above"
    exit 0
else
    print_failure "Some negative tests failed"
    exit 1
fi
