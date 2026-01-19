#!/bin/bash
#
# Calendar App Phase 1 Golden Flow Test - Window D Specification
# Tests: CAL-1 (Launch + Permissions), CAL-2 (Import), CAL-3 (Create), CAL-4 (Bi-directional Sync)
#
# Emits events with traceId: calendar-test-YYYYMMDD-<short>
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/http.sh"
load_env

echo ""
echo "============================================================"
echo "  CALENDAR APP - WINDOW D GOLDEN FLOW TEST"
echo "============================================================"
echo ""

# Generate trace ID for this test run (format: calendar-test-YYYYMMDD-<short>)
SHORT_ID=$(generate_uuid | cut -c1-8)
TRACE_ID="calendar-test-$(date +%Y%m%d)-${SHORT_ID}"
echo "TraceId: $TRACE_ID"
echo ""

# Track results
TESTS_PASSED=0
TESTS_FAILED=0
TOTAL_EVENTS=0
EXPECTED_EVENTS=8

# Initialize state directory for this test run
init_state_dir

# ==============================================================
# CAL-1: Launch + Permissions
# Events: session_started, permission_granted
# ==============================================================
print_step "CAL-1" "Launch + Permissions (session_started, permission_granted)"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - cannot run authenticated tests"
    print_info "Set CLERK_JWT in tools/.env to enable auth tests"
    ((TESTS_FAILED++))
else
    # Emit session_started
    print_info "Emitting calendar.session_started event..."

    session_id=$(generate_uuid)
    session_event_id=$(generate_uuid)
    timestamp=$(get_iso_timestamp)

    session_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${session_event_id}",
            "type": "calendar.session_started",
            "category": "calendar",
            "timestamp": "${timestamp}",
            "source": "calendar-phase1-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "sessionId": "${session_id}",
                "appVersion": "1.0.0",
                "platform": "ios",
                "deviceModel": "iPhone15,2",
                "osVersion": "17.0"
            },
            "metadata": {
                "testRun": true,
                "testId": "CAL-1-session",
                "phase": "phase1",
                "sourceApp": "calendar"
            }
        }
    ]
}
EOF
    )

    response=$(http_post "$PATH_EVENTS_INGEST" "$session_body")
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
        print_success "calendar.session_started event ingested (ID: $session_event_id)"
        store_event_id "calendar" "$session_event_id"
        ((TOTAL_EVENTS++))
    else
        print_failure "Failed to ingest session_started event (status: $status)"
        ((TESTS_FAILED++))
    fi

    # Emit permission_granted
    print_info "Emitting calendar.permission_granted event..."

    permission_event_id=$(generate_uuid)
    timestamp=$(get_iso_timestamp)

    permission_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${permission_event_id}",
            "type": "calendar.permission_granted",
            "category": "calendar",
            "timestamp": "${timestamp}",
            "source": "calendar-phase1-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "permissionScope": "full_access",
                "calendarIds": ["personal", "work"],
                "grantedAt": "${timestamp}",
                "platform": "ios",
                "osVersion": "17.0"
            },
            "metadata": {
                "testRun": true,
                "testId": "CAL-1-permission",
                "phase": "phase1",
                "sourceApp": "calendar"
            }
        }
    ]
}
EOF
    )

    response=$(http_post "$PATH_EVENTS_INGEST" "$permission_body")
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
        print_success "calendar.permission_granted event ingested (ID: $permission_event_id)"
        store_event_id "calendar" "$permission_event_id"
        ((TESTS_PASSED++))
        ((TOTAL_EVENTS++))
    else
        print_failure "Failed to ingest permission_granted event (status: $status)"
        ((TESTS_FAILED++))
    fi
fi

# ==============================================================
# CAL-2: Import from Apple Calendar
# Events: sync_started, sync_completed, event_imported
# ==============================================================
print_step "CAL-2" "Import from Apple Calendar (sync_started, sync_completed, event_imported)"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - skipping import test"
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
            "source": "calendar-phase1-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "syncId": "${sync_id}",
                "syncType": "full",
                "source": "apple_calendar",
                "calendarIds": ["personal", "work"],
                "triggerSource": "manual"
            },
            "metadata": {
                "testRun": true,
                "testId": "CAL-2-sync-start",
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

    # Emit event_imported (simulate importing from Apple Calendar)
    print_info "Emitting calendar.event_imported event..."

    # Calculate dates for test events
    tomorrow=$(date -v+1d -u +%Y-%m-%dT09:00:00Z 2>/dev/null || date -d "+1 day" -u +%Y-%m-%dT09:00:00Z)
    tomorrow_end=$(date -v+1d -u +%Y-%m-%dT10:00:00Z 2>/dev/null || date -d "+1 day" -u +%Y-%m-%dT10:00:00Z)

    imported_event_id=$(generate_uuid)
    external_event_id="apple-cal-$(generate_uuid | cut -c1-8)"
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
            "source": "calendar-phase1-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "eventId": "${imported_event_id}",
                "externalId": "${external_event_id}",
                "title": "Team Standup - Imported",
                "startTime": "${tomorrow}",
                "endTime": "${tomorrow_end}",
                "location": "Conference Room A",
                "attendees": ["team@example.com"],
                "source": "apple_calendar",
                "calendarName": "Work",
                "isAllDay": false,
                "hasReminder": true
            },
            "metadata": {
                "testRun": true,
                "testId": "CAL-2-import",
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
        ((TOTAL_EVENTS++))
    else
        print_failure "Failed to ingest event_imported event (status: $status)"
    fi

    # Emit sync_completed
    print_info "Emitting calendar.sync_completed event..."

    sync_completed_id=$(generate_uuid)
    sync_completed_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${sync_completed_id}",
            "type": "calendar.sync_completed",
            "category": "calendar",
            "timestamp": "$(get_iso_timestamp)",
            "source": "calendar-phase1-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "syncId": "${sync_id}",
                "eventsImported": 1,
                "eventsUpdated": 0,
                "eventsDeleted": 0,
                "duration": 1250,
                "status": "success"
            },
            "metadata": {
                "testRun": true,
                "testId": "CAL-2-sync-complete",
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
        store_event_id "calendar" "$sync_completed_id"
        ((TESTS_PASSED++))
        ((TOTAL_EVENTS++))
    else
        print_failure "Failed to ingest sync_completed event (status: $status)"
        ((TESTS_FAILED++))
    fi
fi

# ==============================================================
# CAL-3: Create Event in Orion
# Event: event_created
# ==============================================================
print_step "CAL-3" "Create Event in Orion (event_created)"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - skipping create test"
    ((TESTS_FAILED++))
else
    print_info "Emitting calendar.event_created event..."

    created_event_id=$(generate_uuid)
    event_create_id=$(generate_uuid)
    timestamp=$(get_iso_timestamp)
    tomorrow=$(date -v+1d -u +%Y-%m-%dT14:00:00Z 2>/dev/null || date -d "+1 day" -u +%Y-%m-%dT14:00:00Z)
    tomorrow_end=$(date -v+1d -u +%Y-%m-%dT15:00:00Z 2>/dev/null || date -d "+1 day" -u +%Y-%m-%dT15:00:00Z)

    create_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${event_create_id}",
            "type": "calendar.event_created",
            "category": "calendar",
            "timestamp": "${timestamp}",
            "source": "calendar-phase1-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "eventId": "${created_event_id}",
                "title": "Test Event from Orion",
                "startTime": "${tomorrow}",
                "endTime": "${tomorrow_end}",
                "location": "Virtual",
                "description": "Test meeting created via Phase 1 golden flow",
                "isLocked": false,
                "calendarName": "Work",
                "createdBy": "test-user"
            },
            "metadata": {
                "testRun": true,
                "testId": "CAL-3",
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
        print_success "calendar.event_created event ingested (ID: $event_create_id)"
        store_event_id "calendar" "$event_create_id"
        ((TESTS_PASSED++))
        ((TOTAL_EVENTS++))
    else
        print_failure "Failed to ingest event_created (status: $status)"
        ((TESTS_FAILED++))
    fi
fi

# ==============================================================
# CAL-4: Bi-directional Sync Toggle Test
# Event: sync_setting_changed (x2)
# ==============================================================
print_step "CAL-4" "Bi-directional Sync Toggle (sync_setting_changed x2)"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - skipping sync toggle test"
    ((TESTS_FAILED++))
else
    sync_toggle_passed=0

    # Toggle OFF
    print_info "Emitting calendar.sync_setting_changed (OFF) event..."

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
            "source": "calendar-phase1-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "setting": "bi_directional_sync",
                "enabled": false,
                "previousValue": true,
                "changedAt": "${timestamp}"
            },
            "metadata": {
                "testRun": true,
                "testId": "CAL-4-off",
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
        print_success "calendar.sync_setting_changed (OFF) event ingested (ID: $toggle_off_id)"
        store_event_id "calendar" "$toggle_off_id"
        ((sync_toggle_passed++))
        ((TOTAL_EVENTS++))
    else
        print_failure "Failed to ingest sync_setting_changed (OFF) event (status: $status)"
    fi

    # Small delay to simulate user interaction
    sleep 1

    # Toggle ON
    print_info "Emitting calendar.sync_setting_changed (ON) event..."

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
            "source": "calendar-phase1-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "setting": "bi_directional_sync",
                "enabled": true,
                "previousValue": false,
                "changedAt": "${timestamp}"
            },
            "metadata": {
                "testRun": true,
                "testId": "CAL-4-on",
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
        print_success "calendar.sync_setting_changed (ON) event ingested (ID: $toggle_on_id)"
        store_event_id "calendar" "$toggle_on_id"
        ((sync_toggle_passed++))
        ((TOTAL_EVENTS++))
    else
        print_failure "Failed to ingest sync_setting_changed (ON) event (status: $status)"
    fi

    if [[ $sync_toggle_passed -eq 2 ]]; then
        ((TESTS_PASSED++))
    else
        ((TESTS_FAILED++))
    fi
fi

# ==============================================================
# Summary
# ==============================================================
echo ""
echo "============================================================"
echo "  WINDOW D GOLDEN FLOW TEST SUMMARY"
echo "============================================================"
echo ""
print_info "Tests Passed: $TESTS_PASSED / 4"
print_info "Total Events Ingested: $TOTAL_EVENTS / $EXPECTED_EVENTS"
print_info "TraceId: $TRACE_ID"
echo ""

# Save results
mkdir -p "$SPINE_STATE_DIR"
cat > "$SPINE_STATE_DIR/phase1_calendar_golden_flow.json" <<EOF
{
    "testsPassed": $TESTS_PASSED,
    "testsFailed": $TESTS_FAILED,
    "totalEvents": $TOTAL_EVENTS,
    "expectedEvents": $EXPECTED_EVENTS,
    "traceId": "$TRACE_ID",
    "timestamp": "$(get_iso_timestamp)",
    "specification": "Window D"
}
EOF

echo "Results saved to: $SPINE_STATE_DIR/phase1_calendar_golden_flow.json"
echo ""

if [[ $TESTS_PASSED -eq 4 && $TOTAL_EVENTS -ge $EXPECTED_EVENTS ]]; then
    print_success "All calendar golden flow tests passed!"
    echo ""
    echo "Window D Criteria Met:"
    echo "  [x] CAL-1: session_started + permission_granted"
    echo "  [x] CAL-2: sync_started + sync_completed + event_imported"
    echo "  [x] CAL-3: event_created"
    echo "  [x] CAL-4: sync_setting_changed (x2)"
    exit 0
else
    print_failure "Some calendar golden flow tests failed"
    echo ""
    echo "Window D Criteria Status:"
    if [[ $TOTAL_EVENTS -ge 2 ]]; then
        echo "  [x] CAL-1: session_started + permission_granted"
    else
        echo "  [ ] CAL-1: session_started + permission_granted"
    fi
    if [[ $TOTAL_EVENTS -ge 5 ]]; then
        echo "  [x] CAL-2: sync_started + sync_completed + event_imported"
    else
        echo "  [ ] CAL-2: sync_started + sync_completed + event_imported"
    fi
    if [[ $TOTAL_EVENTS -ge 6 ]]; then
        echo "  [x] CAL-3: event_created"
    else
        echo "  [ ] CAL-3: event_created"
    fi
    if [[ $TOTAL_EVENTS -ge 8 ]]; then
        echo "  [x] CAL-4: sync_setting_changed (x2)"
    else
        echo "  [ ] CAL-4: sync_setting_changed (x2)"
    fi
    exit 1
fi
