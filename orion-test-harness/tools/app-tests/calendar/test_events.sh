#!/bin/bash
# Calendar App Event Tests
# Tests all 14 calendar event types (CE-1 through CE-8)

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/http.sh"
load_env

echo ""
echo "============================================================"
echo "  CALENDAR APP - EVENT TYPE TESTS"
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
            "category": "calendar",
            "timestamp": "${timestamp}",
            "source": "calendar-app-test",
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
        store_event_id "calendar" "$event_id"
        INGESTED_EVENTS+=("$event_id:$event_type")
        return 0
    else
        print_failure "$event_type ingestion failed (status: $status)"
        return 1
    fi
}

# ==============================================================
# CE-1: calendar.session_started
# ==============================================================
print_step "CE-1" "calendar.session_started"

session_data=$(cat <<'EOF'
{
    "sessionId": "cal-session-test-001",
    "calendarProvider": "apple",
    "connectedCalendars": ["personal", "work", "family"],
    "syncEnabled": true,
    "deviceType": "macos",
    "appVersion": "1.0.0"
}
EOF
)

if ingest_event "CE-1" "calendar.session_started" "$session_data"; then
    ((TESTS_PASSED++))
else
    ((TESTS_FAILED++))
fi

# ==============================================================
# CE-2: calendar.permission_granted / calendar.permission_denied
# ==============================================================
print_step "CE-2" "calendar.permission_granted / calendar.permission_denied"

permission_granted_data=$(cat <<'EOF'
{
    "permissionScope": "full_access",
    "calendarIds": ["personal", "work"],
    "grantedAt": "2024-01-15T09:00:00Z",
    "platform": "macos",
    "osVersion": "14.2"
}
EOF
)

if ingest_event "CE-2a" "calendar.permission_granted" "$permission_granted_data"; then
    ((TESTS_PASSED++))
else
    ((TESTS_FAILED++))
fi

permission_denied_data=$(cat <<'EOF'
{
    "denialReason": "user_declined",
    "permissionRequested": "calendar_read",
    "platform": "ios",
    "osVersion": "17.2",
    "promptCount": 1
}
EOF
)

if ingest_event "CE-2b" "calendar.permission_denied" "$permission_denied_data"; then
    ((TESTS_PASSED++))
else
    ((TESTS_FAILED++))
fi

# ==============================================================
# CE-3: calendar.sync_started / calendar.sync_completed
# ==============================================================
print_step "CE-3" "calendar.sync_started / calendar.sync_completed"

sync_id="sync-$(generate_uuid)"

sync_started_data=$(cat <<EOF
{
    "syncId": "${sync_id}",
    "syncType": "incremental",
    "calendarIds": ["personal", "work"],
    "triggerSource": "background",
    "lastSyncTime": "2024-01-14T09:00:00Z"
}
EOF
)

if ingest_event "CE-3a" "calendar.sync_started" "$sync_started_data"; then
    ((TESTS_PASSED++))
else
    ((TESTS_FAILED++))
fi

sync_completed_data=$(cat <<EOF
{
    "syncId": "${sync_id}",
    "eventsImported": 12,
    "eventsUpdated": 3,
    "eventsDeleted": 1,
    "duration": 2340,
    "status": "success",
    "nextSyncScheduled": "2024-01-15T10:00:00Z"
}
EOF
)

if ingest_event "CE-3b" "calendar.sync_completed" "$sync_completed_data"; then
    ((TESTS_PASSED++))
else
    ((TESTS_FAILED++))
fi

# ==============================================================
# CE-4: calendar.event_imported
# ==============================================================
print_step "CE-4" "calendar.event_imported"

tomorrow=$(date -v+1d -u +%Y-%m-%dT10:00:00Z 2>/dev/null || date -d "+1 day" -u +%Y-%m-%dT10:00:00Z)
tomorrow_end=$(date -v+1d -u +%Y-%m-%dT11:00:00Z 2>/dev/null || date -d "+1 day" -u +%Y-%m-%dT11:00:00Z)

event_imported_data=$(cat <<EOF
{
    "eventId": "evt-imported-001",
    "externalId": "apple-cal-xyz123",
    "title": "Team Standup",
    "startTime": "${tomorrow}",
    "endTime": "${tomorrow_end}",
    "location": "Zoom - Meeting Room 1",
    "attendees": ["alice@example.com", "bob@example.com", "carol@example.com"],
    "source": "apple_calendar",
    "calendarName": "Work",
    "isAllDay": false,
    "hasReminder": true,
    "recurrence": "FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR"
}
EOF
)

if ingest_event "CE-4" "calendar.event_imported" "$event_imported_data"; then
    ((TESTS_PASSED++))
else
    ((TESTS_FAILED++))
fi

# ==============================================================
# CE-5: calendar.event_created / calendar.event_updated / calendar.event_deleted
# ==============================================================
print_step "CE-5" "calendar.event_created / calendar.event_updated / calendar.event_deleted"

event_id="evt-$(generate_uuid)"

event_created_data=$(cat <<EOF
{
    "eventId": "${event_id}",
    "title": "Project Review Meeting",
    "startTime": "${tomorrow}",
    "endTime": "${tomorrow_end}",
    "location": "Conference Room A",
    "description": "Review Q1 project milestones",
    "isLocked": false,
    "calendarName": "Work",
    "createdBy": "user-12345",
    "attendees": ["manager@example.com"]
}
EOF
)

if ingest_event "CE-5a" "calendar.event_created" "$event_created_data"; then
    ((TESTS_PASSED++))
else
    ((TESTS_FAILED++))
fi

new_start=$(date -v+1d -u +%Y-%m-%dT14:00:00Z 2>/dev/null || date -d "+1 day" -u +%Y-%m-%dT14:00:00Z)
new_end=$(date -v+1d -u +%Y-%m-%dT15:00:00Z 2>/dev/null || date -d "+1 day" -u +%Y-%m-%dT15:00:00Z)

event_updated_data=$(cat <<EOF
{
    "eventId": "${event_id}",
    "changes": {
        "startTime": "${new_start}",
        "endTime": "${new_end}",
        "location": "Conference Room B"
    },
    "previousValues": {
        "startTime": "${tomorrow}",
        "endTime": "${tomorrow_end}",
        "location": "Conference Room A"
    },
    "updatedBy": "user-12345",
    "syncedToExternal": true,
    "reason": "Room conflict resolved"
}
EOF
)

if ingest_event "CE-5b" "calendar.event_updated" "$event_updated_data"; then
    ((TESTS_PASSED++))
else
    ((TESTS_FAILED++))
fi

event_deleted_data=$(cat <<EOF
{
    "eventId": "${event_id}",
    "title": "Project Review Meeting",
    "deletedAt": "$(get_iso_timestamp)",
    "deletedBy": "user-12345",
    "deletionReason": "meeting_cancelled",
    "syncedToExternal": true,
    "notifiedAttendees": true
}
EOF
)

if ingest_event "CE-5c" "calendar.event_deleted" "$event_deleted_data"; then
    ((TESTS_PASSED++))
else
    ((TESTS_FAILED++))
fi

# ==============================================================
# CE-6: calendar.event_locked / calendar.event_unlocked
# ==============================================================
print_step "CE-6" "calendar.event_locked / calendar.event_unlocked"

locked_event_id="evt-locked-$(generate_uuid)"

event_locked_data=$(cat <<EOF
{
    "eventId": "${locked_event_id}",
    "title": "Board Meeting",
    "lockedBy": "user-12345",
    "reason": "Critical meeting - cannot be moved by auto-scheduler",
    "lockedAt": "$(get_iso_timestamp)",
    "previouslyMovable": true
}
EOF
)

if ingest_event "CE-6a" "calendar.event_locked" "$event_locked_data"; then
    ((TESTS_PASSED++))
else
    ((TESTS_FAILED++))
fi

event_unlocked_data=$(cat <<EOF
{
    "eventId": "${locked_event_id}",
    "title": "Board Meeting",
    "unlockedBy": "user-12345",
    "unlockedAt": "$(get_iso_timestamp)",
    "reason": "Meeting time finalized, now flexible"
}
EOF
)

if ingest_event "CE-6b" "calendar.event_unlocked" "$event_unlocked_data"; then
    ((TESTS_PASSED++))
else
    ((TESTS_FAILED++))
fi

# ==============================================================
# CE-7: calendar.event_reschedule_proposed / approved / applied
# ==============================================================
print_step "CE-7" "calendar.event_reschedule_proposed / approved / applied"

reschedule_event_id="evt-reschedule-$(generate_uuid)"
proposal_id="proposal-$(generate_uuid)"

proposed_start=$(date -v+2d -u +%Y-%m-%dT09:00:00Z 2>/dev/null || date -d "+2 days" -u +%Y-%m-%dT09:00:00Z)
proposed_end=$(date -v+2d -u +%Y-%m-%dT10:00:00Z 2>/dev/null || date -d "+2 days" -u +%Y-%m-%dT10:00:00Z)

reschedule_proposed_data=$(cat <<EOF
{
    "eventId": "${reschedule_event_id}",
    "proposalId": "${proposal_id}",
    "title": "1:1 with Manager",
    "currentStart": "${tomorrow}",
    "currentEnd": "${tomorrow_end}",
    "proposedStart": "${proposed_start}",
    "proposedEnd": "${proposed_end}",
    "reason": "Conflict with higher priority meeting; moved to next available slot",
    "affectedAttendees": ["manager@example.com"],
    "priority": 2,
    "autoSchedulerVersion": "1.2.0"
}
EOF
)

if ingest_event "CE-7a" "calendar.event_reschedule_proposed" "$reschedule_proposed_data"; then
    ((TESTS_PASSED++))
else
    ((TESTS_FAILED++))
fi

reschedule_approved_data=$(cat <<EOF
{
    "eventId": "${reschedule_event_id}",
    "proposalId": "${proposal_id}",
    "approvedBy": "manager@example.com",
    "approvalMethod": "email",
    "approvedAt": "$(get_iso_timestamp)",
    "responseTime": 3600
}
EOF
)

if ingest_event "CE-7b" "calendar.event_reschedule_approved" "$reschedule_approved_data"; then
    ((TESTS_PASSED++))
else
    ((TESTS_FAILED++))
fi

reschedule_applied_data=$(cat <<EOF
{
    "eventId": "${reschedule_event_id}",
    "proposalId": "${proposal_id}",
    "title": "1:1 with Manager",
    "previousStart": "${tomorrow}",
    "previousEnd": "${tomorrow_end}",
    "newStart": "${proposed_start}",
    "newEnd": "${proposed_end}",
    "reason": "Conflict with higher priority meeting; moved to next available slot",
    "appliedAt": "$(get_iso_timestamp)",
    "syncedToExternal": true,
    "notificationsSent": true
}
EOF
)

if ingest_event "CE-7c" "calendar.event_reschedule_applied" "$reschedule_applied_data"; then
    ((TESTS_PASSED++))
else
    ((TESTS_FAILED++))
fi

# ==============================================================
# CE-8: calendar.event_change_blocked
# ==============================================================
print_step "CE-8" "calendar.event_change_blocked"

blocked_event_id="evt-blocked-$(generate_uuid)"

event_change_blocked_data=$(cat <<EOF
{
    "eventId": "${blocked_event_id}",
    "title": "CEO All-Hands",
    "attemptedChange": {
        "type": "reschedule",
        "proposedStart": "${proposed_start}",
        "proposedEnd": "${proposed_end}"
    },
    "blockReason": "event_locked",
    "blockedAt": "$(get_iso_timestamp)",
    "blockedBy": "system",
    "lockedBy": "executive-assistant",
    "suggestedAlternatives": [
        {
            "start": "2024-01-17T09:00:00Z",
            "end": "2024-01-17T10:00:00Z"
        }
    ]
}
EOF
)

if ingest_event "CE-8" "calendar.event_change_blocked" "$event_change_blocked_data"; then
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

# Event type breakdown
echo "Event Types Tested (14 total):"
echo "  - calendar.session_started"
echo "  - calendar.permission_granted"
echo "  - calendar.permission_denied"
echo "  - calendar.sync_started"
echo "  - calendar.sync_completed"
echo "  - calendar.event_imported"
echo "  - calendar.event_created"
echo "  - calendar.event_updated"
echo "  - calendar.event_deleted"
echo "  - calendar.event_locked"
echo "  - calendar.event_unlocked"
echo "  - calendar.event_reschedule_proposed"
echo "  - calendar.event_reschedule_approved"
echo "  - calendar.event_reschedule_applied"
echo "  - calendar.event_change_blocked"
echo ""

# Save results
mkdir -p "$SPINE_STATE_DIR"
cat > "$SPINE_STATE_DIR/calendar_event_tests.json" <<EOF
{
    "testsPassed": $TESTS_PASSED,
    "testsFailed": $TESTS_FAILED,
    "eventsIngested": ${#INGESTED_EVENTS[@]},
    "timestamp": "$(get_iso_timestamp)"
}
EOF

if [[ $TESTS_FAILED -eq 0 ]]; then
    print_success "All calendar event tests passed!"
    exit 0
else
    print_failure "Some calendar event tests failed"
    exit 1
fi
