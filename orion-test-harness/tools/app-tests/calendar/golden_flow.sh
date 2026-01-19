#!/bin/bash
# Calendar App Golden Flow Test
# Tests: CAL-1 (Silent Sign-In), CAL-2 (Permissions), CAL-3 (Import), CAL-4 (Create/Update + Sync)

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/http.sh"
load_env

echo ""
echo "============================================================"
echo "  CALENDAR APP - GOLDEN FLOW TEST"
echo "============================================================"
echo ""

# Track test results
TESTS_PASSED=0
TESTS_FAILED=0

# ==============================================================
# CAL-1: Silent Sign-In Test
# ==============================================================
print_step "CAL-1" "Silent Sign-In (calendar.session_started)"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - cannot test authenticated endpoints"
    print_info "Set CLERK_JWT in tools/.env to enable auth tests"
    ((TESTS_FAILED++))
else
    print_info "Testing silent sign-in with existing auth..."

    # Test that we can make an authenticated request (simulates silent sign-in)
    response=$(http_get "$PATH_CONSENT_GET" 2>/dev/null || echo "error")
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" ]]; then
        print_success "Auth token valid - silent sign-in successful"

        # Emit calendar.session_started event
        print_info "Emitting calendar.session_started event..."

        session_id=$(generate_uuid)
        event_id=$(generate_uuid)
        timestamp=$(get_iso_timestamp)

        request_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${event_id}",
            "type": "calendar.session_started",
            "category": "calendar",
            "timestamp": "${timestamp}",
            "source": "calendar-app-test",
            "data": {
                "sessionId": "${session_id}",
                "calendarProvider": "apple",
                "connectedCalendars": ["personal", "work"],
                "syncEnabled": true,
                "deviceType": "macos"
            },
            "metadata": {
                "testRun": true,
                "testId": "CAL-1"
            }
        }
    ]
}
EOF
        )

        response=$(http_post "$PATH_EVENTS_INGEST" "$request_body")
        status=$(get_status "$response")

        if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
            print_success "calendar.session_started event ingested (ID: $event_id)"
            store_event_id "calendar" "$event_id"
            ((TESTS_PASSED++))
        else
            print_failure "Failed to ingest session_started event (status: $status)"
            ((TESTS_FAILED++))
        fi
    elif [[ "$status" == "401" ]]; then
        print_failure "Auth token expired or invalid (401 Unauthorized)"
        print_info "Please refresh CLERK_JWT in tools/.env"
        ((TESTS_FAILED++))
    else
        print_failure "Silent sign-in failed (status: $status)"
        ((TESTS_FAILED++))
    fi
fi

# ==============================================================
# CAL-2: Local Calendar Permissions Test
# ==============================================================
print_step "CAL-2" "Local Calendar Permissions (calendar.permission_granted)"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - skipping permissions test"
    ((TESTS_FAILED++))
else
    print_info "Simulating calendar permission check..."

    # Emit calendar.permission_granted event
    event_id=$(generate_uuid)
    timestamp=$(get_iso_timestamp)

    request_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${event_id}",
            "type": "calendar.permission_granted",
            "category": "calendar",
            "timestamp": "${timestamp}",
            "source": "calendar-app-test",
            "data": {
                "permissionScope": "full_access",
                "calendarIds": ["personal", "work", "family"],
                "grantedAt": "${timestamp}",
                "platform": "macos",
                "osVersion": "14.0"
            },
            "metadata": {
                "testRun": true,
                "testId": "CAL-2"
            }
        }
    ]
}
EOF
    )

    print_info "Event ID: $event_id"

    response=$(http_post "$PATH_EVENTS_INGEST" "$request_body")
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
        print_success "calendar.permission_granted event ingested"
        store_event_id "calendar" "$event_id"
        ((TESTS_PASSED++))
    else
        print_failure "Failed to ingest permission_granted event (status: $status)"
        ((TESTS_FAILED++))
    fi
fi

# ==============================================================
# CAL-3: Import from Apple Calendar Test
# ==============================================================
print_step "CAL-3" "Import from Apple Calendar (sync + event_imported)"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - skipping import test"
    ((TESTS_FAILED++))
else
    print_info "Simulating calendar sync and import..."

    sync_id=$(generate_uuid)
    timestamp=$(get_iso_timestamp)

    # First, emit sync_started
    sync_started_id=$(generate_uuid)
    sync_started_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${sync_started_id}",
            "type": "calendar.sync_started",
            "category": "calendar",
            "timestamp": "${timestamp}",
            "source": "calendar-app-test",
            "data": {
                "syncId": "${sync_id}",
                "syncType": "full",
                "calendarIds": ["personal", "work"],
                "triggerSource": "manual"
            },
            "metadata": {
                "testRun": true,
                "testId": "CAL-3-start"
            }
        }
    ]
}
EOF
    )

    response=$(http_post "$PATH_EVENTS_INGEST" "$sync_started_body")
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
        print_success "calendar.sync_started event ingested"
        store_event_id "calendar" "$sync_started_id"
    else
        print_failure "Failed to ingest sync_started event (status: $status)"
    fi

    # Import several calendar events
    print_info "Importing sample calendar events..."

    tomorrow=$(date -v+1d -u +%Y-%m-%dT09:00:00Z 2>/dev/null || date -d "+1 day" -u +%Y-%m-%dT09:00:00Z)
    tomorrow_end=$(date -v+1d -u +%Y-%m-%dT10:00:00Z 2>/dev/null || date -d "+1 day" -u +%Y-%m-%dT10:00:00Z)

    imported_count=0
    for i in 1 2 3; do
        event_id=$(generate_uuid)
        import_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${event_id}",
            "type": "calendar.event_imported",
            "category": "calendar",
            "timestamp": "${timestamp}",
            "source": "calendar-app-test",
            "data": {
                "eventId": "evt-import-${i}",
                "externalId": "apple-cal-${i}",
                "title": "Imported Meeting ${i}",
                "startTime": "${tomorrow}",
                "endTime": "${tomorrow_end}",
                "location": "Conference Room ${i}",
                "attendees": ["user${i}@example.com"],
                "source": "apple_calendar",
                "calendarName": "Work",
                "isAllDay": false,
                "hasReminder": true
            },
            "metadata": {
                "testRun": true,
                "testId": "CAL-3-import-${i}"
            }
        }
    ]
}
EOF
        )

        response=$(http_post "$PATH_EVENTS_INGEST" "$import_body")
        status=$(get_status "$response")

        if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
            store_event_id "calendar" "$event_id"
            ((imported_count++))
        fi
    done

    print_info "Imported $imported_count events"

    # Emit sync_completed
    sync_completed_id=$(generate_uuid)
    sync_completed_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${sync_completed_id}",
            "type": "calendar.sync_completed",
            "category": "calendar",
            "timestamp": "$(get_iso_timestamp)",
            "source": "calendar-app-test",
            "data": {
                "syncId": "${sync_id}",
                "eventsImported": ${imported_count},
                "eventsUpdated": 0,
                "eventsDeleted": 0,
                "duration": 1250,
                "status": "success"
            },
            "metadata": {
                "testRun": true,
                "testId": "CAL-3-complete"
            }
        }
    ]
}
EOF
    )

    response=$(http_post "$PATH_EVENTS_INGEST" "$sync_completed_body")
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
        print_success "calendar.sync_completed event ingested"
        store_event_id "calendar" "$sync_completed_id"
        ((TESTS_PASSED++))
    else
        print_failure "Failed to ingest sync_completed event (status: $status)"
        ((TESTS_FAILED++))
    fi
fi

# ==============================================================
# CAL-4: Create/Update Event + Bi-directional Sync
# ==============================================================
print_step "CAL-4" "Create/Update Event + Bi-directional Sync"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - skipping create/update test"
    ((TESTS_FAILED++))
else
    print_info "Testing event creation in Orion..."

    created_event_id="evt-$(generate_uuid)"
    timestamp=$(get_iso_timestamp)
    tomorrow=$(date -v+1d -u +%Y-%m-%dT14:00:00Z 2>/dev/null || date -d "+1 day" -u +%Y-%m-%dT14:00:00Z)
    tomorrow_end=$(date -v+1d -u +%Y-%m-%dT15:00:00Z 2>/dev/null || date -d "+1 day" -u +%Y-%m-%dT15:00:00Z)

    # Create event
    create_event_id=$(generate_uuid)
    create_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${create_event_id}",
            "type": "calendar.event_created",
            "category": "calendar",
            "timestamp": "${timestamp}",
            "source": "calendar-app-test",
            "data": {
                "eventId": "${created_event_id}",
                "title": "Golden Flow Test Meeting",
                "startTime": "${tomorrow}",
                "endTime": "${tomorrow_end}",
                "location": "Virtual",
                "description": "Test meeting created via golden flow",
                "isLocked": false,
                "calendarName": "Work",
                "createdBy": "test-user"
            },
            "metadata": {
                "testRun": true,
                "testId": "CAL-4-create"
            }
        }
    ]
}
EOF
    )

    response=$(http_post "$PATH_EVENTS_INGEST" "$create_body")
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
        print_success "calendar.event_created ingested (Event: $created_event_id)"
        store_event_id "calendar" "$create_event_id"
    else
        print_failure "Failed to ingest event_created (status: $status)"
        ((TESTS_FAILED++))
    fi

    # Update the event (simulate time change)
    print_info "Testing event update..."

    new_start=$(date -v+1d -u +%Y-%m-%dT15:00:00Z 2>/dev/null || date -d "+1 day" -u +%Y-%m-%dT15:00:00Z)
    new_end=$(date -v+1d -u +%Y-%m-%dT16:00:00Z 2>/dev/null || date -d "+1 day" -u +%Y-%m-%dT16:00:00Z)

    update_event_id=$(generate_uuid)
    update_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${update_event_id}",
            "type": "calendar.event_updated",
            "category": "calendar",
            "timestamp": "$(get_iso_timestamp)",
            "source": "calendar-app-test",
            "data": {
                "eventId": "${created_event_id}",
                "changes": {
                    "startTime": "${new_start}",
                    "endTime": "${new_end}"
                },
                "previousValues": {
                    "startTime": "${tomorrow}",
                    "endTime": "${tomorrow_end}"
                },
                "updatedBy": "test-user",
                "syncedToExternal": true
            },
            "metadata": {
                "testRun": true,
                "testId": "CAL-4-update"
            }
        }
    ]
}
EOF
    )

    response=$(http_post "$PATH_EVENTS_INGEST" "$update_body")
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
        print_success "calendar.event_updated ingested (bi-directional sync simulated)"
        store_event_id "calendar" "$update_event_id"
        ((TESTS_PASSED++))
    else
        print_failure "Failed to ingest event_updated (status: $status)"
        ((TESTS_FAILED++))
    fi
fi

# ==============================================================
# Verify Events via Admin Endpoint (if available)
# ==============================================================
echo ""
print_step "VERIFY" "Admin Endpoint Verification"

if [[ -n "${ADMIN_API_KEY:-}" ]]; then
    print_info "Waiting 2 seconds for event processing..."
    sleep 2

    calendar_events=$(get_event_ids "calendar")
    if [[ -n "$calendar_events" ]]; then
        event_count=$(echo "$calendar_events" | wc -l | tr -d ' ')
        print_info "Stored $event_count calendar event IDs"

        # Verify a sample event
        sample_event=$(echo "$calendar_events" | head -n1)
        admin_response=$(http_admin_get "${PATH_ADMIN_DELIVERY}?eventId=${sample_event}" 2>/dev/null || echo "error")
        admin_status=$(get_status "$admin_response")

        if [[ "$admin_status" == "200" ]]; then
            print_success "Sample event verified in delivery system"
        elif [[ "$admin_status" == "404" ]]; then
            print_info "Event still processing (async)"
        else
            print_failure "Admin verification returned status: $admin_status"
        fi
    fi
else
    print_info "ADMIN_API_KEY not set - skipping admin verification"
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

# Save results
mkdir -p "$SPINE_STATE_DIR"
cat > "$SPINE_STATE_DIR/calendar_golden_flow.json" <<EOF
{
    "testsPassed": $TESTS_PASSED,
    "testsFailed": $TESTS_FAILED,
    "timestamp": "$(get_iso_timestamp)"
}
EOF

if [[ $TESTS_FAILED -eq 0 ]]; then
    print_success "All golden flow tests passed!"
    exit 0
else
    print_failure "Some golden flow tests failed"
    exit 1
fi
