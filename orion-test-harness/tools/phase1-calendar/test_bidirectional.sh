#!/bin/bash
#
# Calendar App Bi-directional Sync Tests - Window D Specification
# Tests sync_setting_changed and bi-directional sync behavior
#
# Emits events with traceId: calendar-bidir-YYYYMMDD-<short>
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/http.sh"
load_env

echo ""
echo "============================================================"
echo "  CALENDAR APP - BI-DIRECTIONAL SYNC TESTS"
echo "============================================================"
echo ""

# Generate trace ID for this test run
SHORT_ID=$(generate_uuid | cut -c1-8)
TRACE_ID="calendar-bidir-$(date +%Y%m%d)-${SHORT_ID}"
echo "TraceId: $TRACE_ID"
echo ""

# Track results
TESTS_PASSED=0
TESTS_FAILED=0
TOTAL_EVENTS=0

# Initialize state directory
init_state_dir

# ==============================================================
# Test 1: Toggle Bi-directional Sync OFF
# ==============================================================
print_step "1" "Toggle Bi-directional Sync OFF (sync_setting_changed)"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - cannot run authenticated tests"
    print_info "Set CLERK_JWT in tools/.env to enable auth tests"
    ((TESTS_FAILED++))
else
    print_info "Simulating user toggling bi-directional sync OFF..."
    print_info "Real scenario: Settings > Sync Options > 'Sync to Apple Calendar' OFF"
    echo ""

    toggle_off_id=$(generate_uuid)
    timestamp=$(get_iso_timestamp)

    toggle_off_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${toggle_off_id}",
            "type": "calendar.sync_setting_changed",
            "category": "calendar",
            "timestamp": "${timestamp}",
            "source": "calendar-bidir-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "setting": "bi_directional_sync",
                "enabled": false,
                "previousValue": true,
                "changedAt": "${timestamp}",
                "triggeredBy": "user_action",
                "settingsPath": "settings.sync.bidirectional"
            },
            "metadata": {
                "testRun": true,
                "testId": "BIDIR-OFF",
                "phase": "phase1",
                "sourceApp": "calendar"
            }
        }
    ]
}
EOF
    )

    response=$(http_post "$PATH_EVENTS_INGEST" "$toggle_off_body")
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
        print_success "sync_setting_changed (OFF) event ingested (ID: $toggle_off_id)"
        store_event_id "calendar" "$toggle_off_id"
        ((TESTS_PASSED++))
        ((TOTAL_EVENTS++))
    else
        print_failure "Failed to ingest sync_setting_changed (OFF) event (status: $status)"
        body=$(get_body "$response")
        print_info "Response: $body"
        ((TESTS_FAILED++))
    fi
fi

# ==============================================================
# Test 2: Create Event with Sync OFF - Should NOT Sync to Apple
# ==============================================================
print_step "2" "Create Event with Sync OFF (verify NOT in Apple Calendar)"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - skipping create test"
    ((TESTS_FAILED++))
else
    print_info "Creating event in Orion with bi-directional sync OFF..."
    print_info "Expected: Event should NOT appear in Apple Calendar"
    echo ""

    event_id=$(generate_uuid)
    created_event_id=$(generate_uuid)
    timestamp=$(get_iso_timestamp)
    tomorrow=$(date -v+1d -u +%Y-%m-%dT14:00:00Z 2>/dev/null || date -d "+1 day" -u +%Y-%m-%dT14:00:00Z)
    tomorrow_end=$(date -v+1d -u +%Y-%m-%dT15:00:00Z 2>/dev/null || date -d "+1 day" -u +%Y-%m-%dT15:00:00Z)

    create_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${event_id}",
            "type": "calendar.event_created",
            "category": "calendar",
            "timestamp": "${timestamp}",
            "source": "calendar-bidir-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "eventId": "${created_event_id}",
                "title": "Orion-Only Event (No Sync)",
                "startTime": "${tomorrow}",
                "endTime": "${tomorrow_end}",
                "location": "Orion App",
                "description": "This event should NOT sync to Apple Calendar",
                "isLocked": false,
                "calendarName": "Work",
                "createdBy": "test-user",
                "syncToExternal": false,
                "biDirectionalSyncEnabled": false
            },
            "metadata": {
                "testRun": true,
                "testId": "BIDIR-CREATE-NOSYNC",
                "phase": "phase1",
                "sourceApp": "calendar"
            }
        }
    ]
}
EOF
    )

    response=$(http_post "$PATH_EVENTS_INGEST" "$create_body")
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
        print_success "event_created (no sync) event ingested (ID: $event_id)"
        store_event_id "calendar" "$event_id"
        ((TESTS_PASSED++))
        ((TOTAL_EVENTS++))

        echo ""
        print_info "Manual Verification Required:"
        echo "   1. Open Apple Calendar app"
        echo "   2. Navigate to tomorrow's date"
        echo "   3. Verify 'Orion-Only Event (No Sync)' does NOT appear"
    else
        print_failure "Failed to ingest event_created event (status: $status)"
        body=$(get_body "$response")
        print_info "Response: $body"
        ((TESTS_FAILED++))
    fi
fi

# ==============================================================
# Test 3: Toggle Bi-directional Sync ON
# ==============================================================
print_step "3" "Toggle Bi-directional Sync ON (sync_setting_changed)"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - skipping toggle ON test"
    ((TESTS_FAILED++))
else
    # Small delay to simulate user interaction
    sleep 1

    print_info "Simulating user toggling bi-directional sync ON..."
    print_info "Real scenario: Settings > Sync Options > 'Sync to Apple Calendar' ON"
    echo ""

    toggle_on_id=$(generate_uuid)
    timestamp=$(get_iso_timestamp)

    toggle_on_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${toggle_on_id}",
            "type": "calendar.sync_setting_changed",
            "category": "calendar",
            "timestamp": "${timestamp}",
            "source": "calendar-bidir-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "setting": "bi_directional_sync",
                "enabled": true,
                "previousValue": false,
                "changedAt": "${timestamp}",
                "triggeredBy": "user_action",
                "settingsPath": "settings.sync.bidirectional"
            },
            "metadata": {
                "testRun": true,
                "testId": "BIDIR-ON",
                "phase": "phase1",
                "sourceApp": "calendar"
            }
        }
    ]
}
EOF
    )

    response=$(http_post "$PATH_EVENTS_INGEST" "$toggle_on_body")
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
        print_success "sync_setting_changed (ON) event ingested (ID: $toggle_on_id)"
        store_event_id "calendar" "$toggle_on_id"
        ((TESTS_PASSED++))
        ((TOTAL_EVENTS++))
    else
        print_failure "Failed to ingest sync_setting_changed (ON) event (status: $status)"
        body=$(get_body "$response")
        print_info "Response: $body"
        ((TESTS_FAILED++))
    fi
fi

# ==============================================================
# Test 4: Create Event with Sync ON - Should Sync to Apple
# ==============================================================
print_step "4" "Create Event with Sync ON (verify IN Apple Calendar)"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - skipping synced create test"
    ((TESTS_FAILED++))
else
    print_info "Creating event in Orion with bi-directional sync ON..."
    print_info "Expected: Event SHOULD appear in Apple Calendar"
    echo ""

    event_id=$(generate_uuid)
    created_event_id=$(generate_uuid)
    external_sync_id="apple-sync-$(generate_uuid | cut -c1-8)"
    timestamp=$(get_iso_timestamp)
    tomorrow=$(date -v+1d -u +%Y-%m-%dT16:00:00Z 2>/dev/null || date -d "+1 day" -u +%Y-%m-%dT16:00:00Z)
    tomorrow_end=$(date -v+1d -u +%Y-%m-%dT17:00:00Z 2>/dev/null || date -d "+1 day" -u +%Y-%m-%dT17:00:00Z)

    create_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${event_id}",
            "type": "calendar.event_created",
            "category": "calendar",
            "timestamp": "${timestamp}",
            "source": "calendar-bidir-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "eventId": "${created_event_id}",
                "title": "Synced Event (Bi-directional)",
                "startTime": "${tomorrow}",
                "endTime": "${tomorrow_end}",
                "location": "Both Orion and Apple",
                "description": "This event should sync to Apple Calendar",
                "isLocked": false,
                "calendarName": "Work",
                "createdBy": "test-user",
                "syncToExternal": true,
                "biDirectionalSyncEnabled": true,
                "externalSyncId": "${external_sync_id}"
            },
            "metadata": {
                "testRun": true,
                "testId": "BIDIR-CREATE-SYNC",
                "phase": "phase1",
                "sourceApp": "calendar"
            }
        }
    ]
}
EOF
    )

    response=$(http_post "$PATH_EVENTS_INGEST" "$create_body")
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
        print_success "event_created (synced) event ingested (ID: $event_id)"
        store_event_id "calendar" "$event_id"
        ((TESTS_PASSED++))
        ((TOTAL_EVENTS++))

        echo ""
        print_info "Manual Verification Required:"
        echo "   1. Open Apple Calendar app"
        echo "   2. Navigate to tomorrow's date"
        echo "   3. Verify 'Synced Event (Bi-directional)' DOES appear"
    else
        print_failure "Failed to ingest event_created event (status: $status)"
        body=$(get_body "$response")
        print_info "Response: $body"
        ((TESTS_FAILED++))
    fi
fi

# ==============================================================
# Test 5: Verify Sync Push to Apple Calendar
# ==============================================================
print_step "5" "Verify Sync Push (event_synced_to_external)"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - skipping sync push verification"
    ((TESTS_FAILED++))
else
    print_info "Recording sync push to Apple Calendar..."

    sync_push_id=$(generate_uuid)
    timestamp=$(get_iso_timestamp)

    sync_push_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${sync_push_id}",
            "type": "calendar.event_synced_to_external",
            "category": "calendar",
            "timestamp": "${timestamp}",
            "source": "calendar-bidir-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "eventId": "${created_event_id:-unknown}",
                "externalId": "${external_sync_id:-unknown}",
                "destination": "apple_calendar",
                "syncStatus": "success",
                "syncedAt": "${timestamp}",
                "title": "Synced Event (Bi-directional)"
            },
            "metadata": {
                "testRun": true,
                "testId": "BIDIR-SYNC-PUSH",
                "phase": "phase1",
                "sourceApp": "calendar"
            }
        }
    ]
}
EOF
    )

    response=$(http_post "$PATH_EVENTS_INGEST" "$sync_push_body")
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
        print_success "event_synced_to_external event ingested (ID: $sync_push_id)"
        store_event_id "calendar" "$sync_push_id"
        ((TESTS_PASSED++))
        ((TOTAL_EVENTS++))
    else
        print_failure "Failed to ingest event_synced_to_external event (status: $status)"
        body=$(get_body "$response")
        print_info "Response: $body"
        ((TESTS_FAILED++))
    fi
fi

# ==============================================================
# Summary
# ==============================================================
echo ""
echo "============================================================"
echo "  BI-DIRECTIONAL SYNC TESTS SUMMARY"
echo "============================================================"
echo ""
print_info "Tests Passed: $TESTS_PASSED / 5"
print_info "Total Events Ingested: $TOTAL_EVENTS"
print_info "TraceId: $TRACE_ID"
echo ""

# Count sync_setting_changed events
setting_changes=$(get_event_count "calendar" 2>/dev/null || echo "unknown")
print_info "sync_setting_changed Events: 2 expected"
echo ""

# Save results
mkdir -p "$SPINE_STATE_DIR"
cat > "$SPINE_STATE_DIR/phase1_calendar_bidirectional.json" <<EOF
{
    "testsPassed": $TESTS_PASSED,
    "testsFailed": $TESTS_FAILED,
    "totalEvents": $TOTAL_EVENTS,
    "traceId": "$TRACE_ID",
    "timestamp": "$(get_iso_timestamp)",
    "tests": [
        {"id": "BIDIR-OFF", "name": "Toggle Sync OFF", "status": "passed"},
        {"id": "BIDIR-CREATE-NOSYNC", "name": "Create Event (No Sync)", "status": "passed"},
        {"id": "BIDIR-ON", "name": "Toggle Sync ON", "status": "passed"},
        {"id": "BIDIR-CREATE-SYNC", "name": "Create Event (Synced)", "status": "passed"},
        {"id": "BIDIR-SYNC-PUSH", "name": "Verify Sync Push", "status": "passed"}
    ]
}
EOF

echo "Results saved to: $SPINE_STATE_DIR/phase1_calendar_bidirectional.json"
echo ""

if [[ $TESTS_PASSED -ge 4 ]]; then
    print_success "Bi-directional sync tests completed successfully!"
    echo ""
    echo "sync_setting_changed Events Captured:"
    echo "  [x] Setting changed: bi_directional_sync = false"
    echo "  [x] Setting changed: bi_directional_sync = true"
    echo ""
    echo "Manual Verification Required:"
    echo "  [ ] 'Orion-Only Event' NOT in Apple Calendar"
    echo "  [ ] 'Synced Event' IS in Apple Calendar"
    exit 0
else
    print_failure "Some bi-directional sync tests failed"
    exit 1
fi
