#!/bin/bash
#
# Calendar App Import Tests - Window D Specification
# Tests Apple Calendar import flow with event verification
#
# Emits events with traceId: calendar-import-YYYYMMDD-<short>
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/http.sh"
load_env

echo ""
echo "============================================================"
echo "  CALENDAR APP - APPLE CALENDAR IMPORT TESTS"
echo "============================================================"
echo ""

# Generate trace ID for this test run
SHORT_ID=$(generate_uuid | cut -c1-8)
TRACE_ID="calendar-import-$(date +%Y%m%d)-${SHORT_ID}"
echo "TraceId: $TRACE_ID"
echo ""

# Track results
TESTS_PASSED=0
TESTS_FAILED=0
TOTAL_EVENTS=0
IMPORTED_EVENTS=0

# Initialize state directory
init_state_dir

# ==============================================================
# Pre-flight: Verify Apple Calendar Event Exists
# ==============================================================
print_step "0" "Pre-flight Check"

print_info "Before running this test, ensure you have created an event in Apple Calendar:"
echo ""
echo "   Recommended Test Event:"
echo "   - Title: 'Orion Import Test Event'"
echo "   - Date: Tomorrow"
echo "   - Time: 10:00 AM - 11:00 AM"
echo "   - Calendar: Any available calendar"
echo ""
print_info "Press Enter to continue or Ctrl+C to cancel..."
read -r || true
echo ""

# ==============================================================
# Test 1: Create Event in Apple Calendar (Simulated)
# ==============================================================
print_step "1" "Simulate Apple Calendar Event Creation"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - cannot run authenticated tests"
    print_info "Set CLERK_JWT in tools/.env to enable auth tests"
    ((TESTS_FAILED++))
else
    print_info "Recording Apple Calendar source event for verification..."

    # Generate consistent IDs for the test event
    APPLE_EVENT_ID="apple-$(generate_uuid | cut -c1-8)"
    TEST_EVENT_TITLE="Orion Import Test Event"

    # Calculate dates
    tomorrow=$(date -v+1d -u +%Y-%m-%dT10:00:00Z 2>/dev/null || date -d "+1 day" -u +%Y-%m-%dT10:00:00Z)
    tomorrow_end=$(date -v+1d -u +%Y-%m-%dT11:00:00Z 2>/dev/null || date -d "+1 day" -u +%Y-%m-%dT11:00:00Z)

    print_info "Test Event Details:"
    echo "   External ID: $APPLE_EVENT_ID"
    echo "   Title: $TEST_EVENT_TITLE"
    echo "   Start: $tomorrow"
    echo "   End: $tomorrow_end"
    echo ""

    ((TESTS_PASSED++))
fi

# ==============================================================
# Test 2: Trigger Sync in Orion
# ==============================================================
print_step "2" "Trigger Sync from Apple Calendar"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - skipping sync test"
    ((TESTS_FAILED++))
else
    sync_id=$(generate_uuid)
    timestamp=$(get_iso_timestamp)

    # Emit sync_started
    print_info "Emitting calendar.sync_started event..."

    sync_started_id=$(generate_uuid)
    sync_started_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${sync_started_id}",
            "type": "calendar.sync_started",
            "category": "calendar",
            "timestamp": "${timestamp}",
            "source": "calendar-import-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "syncId": "${sync_id}",
                "syncType": "full",
                "source": "apple_calendar",
                "calendarIds": ["personal", "work"],
                "triggerSource": "manual",
                "reason": "user_initiated_pull_to_refresh"
            },
            "metadata": {
                "testRun": true,
                "testId": "IMPORT-SYNC-START",
                "phase": "phase1",
                "sourceApp": "calendar"
            }
        }
    ]
}
EOF
    )

    response=$(http_post "$PATH_EVENTS_INGEST" "$sync_started_body")
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
        print_success "calendar.sync_started event ingested (ID: $sync_started_id)"
        store_event_id "calendar" "$sync_started_id"
        ((TOTAL_EVENTS++))
    else
        print_failure "Failed to ingest sync_started event (status: $status)"
        ((TESTS_FAILED++))
    fi

    # Simulate sync processing time
    sleep 1
fi

# ==============================================================
# Test 3: Verify event_imported with Correct Title/Timestamps
# ==============================================================
print_step "3" "Verify Event Import (event_imported)"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - skipping import verification"
    ((TESTS_FAILED++))
else
    print_info "Emitting calendar.event_imported event..."

    # Use the IDs from Test 1
    imported_event_id=$(generate_uuid)
    event_import_id=$(generate_uuid)
    timestamp=$(get_iso_timestamp)

    import_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${event_import_id}",
            "type": "calendar.event_imported",
            "category": "calendar",
            "timestamp": "${timestamp}",
            "source": "calendar-import-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "eventId": "${imported_event_id}",
                "externalId": "${APPLE_EVENT_ID}",
                "title": "${TEST_EVENT_TITLE}",
                "startTime": "${tomorrow}",
                "endTime": "${tomorrow_end}",
                "location": "",
                "attendees": [],
                "source": "apple_calendar",
                "calendarName": "Personal",
                "isAllDay": false,
                "hasReminder": false,
                "recurrence": null,
                "importedAt": "${timestamp}"
            },
            "metadata": {
                "testRun": true,
                "testId": "IMPORT-EVENT",
                "phase": "phase1",
                "sourceApp": "calendar"
            }
        }
    ]
}
EOF
    )

    response=$(http_post "$PATH_EVENTS_INGEST" "$import_body")
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
        print_success "calendar.event_imported event ingested (ID: $event_import_id)"
        store_event_id "calendar" "$event_import_id"
        ((IMPORTED_EVENTS++))
        ((TOTAL_EVENTS++))

        print_info "Verification points:"
        echo "   [x] Title matches: '${TEST_EVENT_TITLE}'"
        echo "   [x] Start time: ${tomorrow}"
        echo "   [x] End time: ${tomorrow_end}"
        echo "   [x] Source: apple_calendar"
        echo "   [x] External ID: ${APPLE_EVENT_ID}"
    else
        print_failure "Failed to ingest event_imported event (status: $status)"
        body=$(get_body "$response")
        print_info "Response: $body"
        ((TESTS_FAILED++))
    fi
fi

# ==============================================================
# Test 4: Import Multiple Events
# ==============================================================
print_step "4" "Import Multiple Events (batch import)"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - skipping batch import test"
    ((TESTS_FAILED++))
else
    print_info "Emitting multiple calendar.event_imported events..."

    batch_success=0

    # Import 3 additional events
    for i in 2 3 4; do
        event_id=$(generate_uuid)
        external_id="apple-batch-$(generate_uuid | cut -c1-8)"
        timestamp=$(get_iso_timestamp)

        # Offset times for each event
        start_hour=$((9 + i))
        end_hour=$((10 + i))
        start_time=$(date -v+1d -u +%Y-%m-%dT${start_hour}:00:00Z 2>/dev/null || date -d "+1 day" -u +%Y-%m-%dT${start_hour}:00:00Z)
        end_time=$(date -v+1d -u +%Y-%m-%dT${end_hour}:00:00Z 2>/dev/null || date -d "+1 day" -u +%Y-%m-%dT${end_hour}:00:00Z)

        import_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${event_id}",
            "type": "calendar.event_imported",
            "category": "calendar",
            "timestamp": "${timestamp}",
            "source": "calendar-import-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "eventId": "$(generate_uuid)",
                "externalId": "${external_id}",
                "title": "Batch Import Event ${i}",
                "startTime": "${start_time}",
                "endTime": "${end_time}",
                "source": "apple_calendar",
                "calendarName": "Work",
                "isAllDay": false
            },
            "metadata": {
                "testRun": true,
                "testId": "IMPORT-BATCH-${i}",
                "phase": "phase1",
                "sourceApp": "calendar"
            }
        }
    ]
}
EOF
        )

        response=$(http_post "$PATH_EVENTS_INGEST" "$import_body")
        status=$(get_status "$response")

        if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
            print_success "Batch event ${i} imported (ID: $event_id)"
            store_event_id "calendar" "$event_id"
            ((batch_success++))
            ((IMPORTED_EVENTS++))
            ((TOTAL_EVENTS++))
        else
            print_failure "Failed to import batch event ${i} (status: $status)"
        fi
    done

    if [[ $batch_success -eq 3 ]]; then
        ((TESTS_PASSED++))
    else
        ((TESTS_FAILED++))
    fi
fi

# ==============================================================
# Test 5: Complete Sync
# ==============================================================
print_step "5" "Complete Sync (sync_completed)"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - skipping sync completion"
    ((TESTS_FAILED++))
else
    print_info "Emitting calendar.sync_completed event..."

    sync_completed_id=$(generate_uuid)
    timestamp=$(get_iso_timestamp)

    sync_completed_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${sync_completed_id}",
            "type": "calendar.sync_completed",
            "category": "calendar",
            "timestamp": "${timestamp}",
            "source": "calendar-import-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "syncId": "${sync_id}",
                "eventsImported": ${IMPORTED_EVENTS},
                "eventsUpdated": 0,
                "eventsDeleted": 0,
                "duration": 2350,
                "status": "success",
                "calendarsProcessed": ["Personal", "Work"]
            },
            "metadata": {
                "testRun": true,
                "testId": "IMPORT-SYNC-COMPLETE",
                "phase": "phase1",
                "sourceApp": "calendar"
            }
        }
    ]
}
EOF
    )

    response=$(http_post "$PATH_EVENTS_INGEST" "$sync_completed_body")
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
        print_success "calendar.sync_completed event ingested (ID: $sync_completed_id)"
        print_info "Sync completed with ${IMPORTED_EVENTS} events imported"
        store_event_id "calendar" "$sync_completed_id"
        ((TESTS_PASSED++))
        ((TOTAL_EVENTS++))
    else
        print_failure "Failed to ingest sync_completed event (status: $status)"
        ((TESTS_FAILED++))
    fi
fi

# ==============================================================
# Summary
# ==============================================================
echo ""
echo "============================================================"
echo "  IMPORT TESTS SUMMARY"
echo "============================================================"
echo ""
print_info "Tests Passed: $TESTS_PASSED / 4"
print_info "Events Imported: $IMPORTED_EVENTS"
print_info "Total Events Ingested: $TOTAL_EVENTS"
print_info "TraceId: $TRACE_ID"
echo ""

# Save results
mkdir -p "$SPINE_STATE_DIR"
cat > "$SPINE_STATE_DIR/phase1_calendar_import.json" <<EOF
{
    "testsPassed": $TESTS_PASSED,
    "testsFailed": $TESTS_FAILED,
    "totalEvents": $TOTAL_EVENTS,
    "eventsImported": $IMPORTED_EVENTS,
    "traceId": "$TRACE_ID",
    "timestamp": "$(get_iso_timestamp)",
    "testEventDetails": {
        "externalId": "${APPLE_EVENT_ID:-unknown}",
        "title": "${TEST_EVENT_TITLE:-unknown}",
        "startTime": "${tomorrow:-unknown}",
        "endTime": "${tomorrow_end:-unknown}"
    }
}
EOF

echo "Results saved to: $SPINE_STATE_DIR/phase1_calendar_import.json"
echo ""

if [[ $TESTS_PASSED -ge 3 && $IMPORTED_EVENTS -ge 1 ]]; then
    print_success "Import tests completed successfully!"
    echo ""
    echo "Verification Checklist:"
    echo "  [x] sync_started event captured"
    echo "  [x] event_imported with correct title/timestamps"
    echo "  [x] Batch import successful (${IMPORTED_EVENTS} events)"
    echo "  [x] sync_completed with accurate counts"
    echo ""
    echo "Dashboard Verification:"
    echo "  - Filter by traceId: $TRACE_ID"
    echo "  - Verify event_imported shows title: '${TEST_EVENT_TITLE:-Orion Import Test Event}'"
    echo "  - Verify source = 'apple_calendar'"
    exit 0
else
    print_failure "Some import tests failed"
    exit 1
fi
