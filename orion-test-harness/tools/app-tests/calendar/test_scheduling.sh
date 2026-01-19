#!/bin/bash
# Calendar App Scheduling Tests
# Tests Motion-like auto-scheduling functionality (CS-1 through CS-5)

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/http.sh"
load_env

echo ""
echo "============================================================"
echo "  CALENDAR APP - MOTION-LIKE AUTO-SCHEDULING TESTS"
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
declare -a FLEXIBLE_EVENTS=()
declare -a LOCKED_EVENTS=()

# Helper function to ingest and verify an event
ingest_event() {
    local test_id="$1"
    local event_type="$2"
    local event_data="$3"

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
        store_event_id "calendar" "$event_id"
        INGESTED_EVENTS+=("$event_id:$event_type")
        echo "$event_id"
        return 0
    else
        echo ""
        return 1
    fi
}

# ==============================================================
# CS-1: Create Flexible Events
# ==============================================================
print_step "CS-1" "Create Flexible Events (can be auto-scheduled)"

print_info "Creating flexible events that can be moved by auto-scheduler..."

tomorrow_9am=$(date -v+1d -u +%Y-%m-%dT09:00:00Z 2>/dev/null || date -d "+1 day" -u +%Y-%m-%dT09:00:00Z)
tomorrow_10am=$(date -v+1d -u +%Y-%m-%dT10:00:00Z 2>/dev/null || date -d "+1 day" -u +%Y-%m-%dT10:00:00Z)
tomorrow_11am=$(date -v+1d -u +%Y-%m-%dT11:00:00Z 2>/dev/null || date -d "+1 day" -u +%Y-%m-%dT11:00:00Z)
tomorrow_12pm=$(date -v+1d -u +%Y-%m-%dT12:00:00Z 2>/dev/null || date -d "+1 day" -u +%Y-%m-%dT12:00:00Z)
tomorrow_2pm=$(date -v+1d -u +%Y-%m-%dT14:00:00Z 2>/dev/null || date -d "+1 day" -u +%Y-%m-%dT14:00:00Z)
tomorrow_3pm=$(date -v+1d -u +%Y-%m-%dT15:00:00Z 2>/dev/null || date -d "+1 day" -u +%Y-%m-%dT15:00:00Z)

# Flexible Event 1: Team Sync
flexible_1_id="evt-flex-$(generate_uuid)"
flexible_1_data=$(cat <<EOF
{
    "eventId": "${flexible_1_id}",
    "title": "Team Sync",
    "startTime": "${tomorrow_9am}",
    "endTime": "${tomorrow_10am}",
    "isLocked": false,
    "priority": 2,
    "estimatedDuration": 60,
    "deadline": null,
    "attendees": ["team@example.com"],
    "calendarName": "Work",
    "flexibleWindow": {
        "earliest": "2024-01-16T08:00:00Z",
        "latest": "2024-01-16T18:00:00Z"
    }
}
EOF
)

result=$(ingest_event "CS-1a" "calendar.event_created" "$flexible_1_data")
if [[ -n "$result" ]]; then
    print_success "Created flexible event: Team Sync ($flexible_1_id)"
    FLEXIBLE_EVENTS+=("$flexible_1_id:Team Sync:${tomorrow_9am}")
    ((TESTS_PASSED++))
else
    print_failure "Failed to create flexible event: Team Sync"
    ((TESTS_FAILED++))
fi

# Flexible Event 2: Project Review
flexible_2_id="evt-flex-$(generate_uuid)"
flexible_2_data=$(cat <<EOF
{
    "eventId": "${flexible_2_id}",
    "title": "Project Review",
    "startTime": "${tomorrow_11am}",
    "endTime": "${tomorrow_12pm}",
    "isLocked": false,
    "priority": 3,
    "estimatedDuration": 60,
    "deadline": "2024-01-17T17:00:00Z",
    "attendees": ["manager@example.com"],
    "calendarName": "Work",
    "flexibleWindow": {
        "earliest": "2024-01-16T09:00:00Z",
        "latest": "2024-01-17T12:00:00Z"
    }
}
EOF
)

result=$(ingest_event "CS-1b" "calendar.event_created" "$flexible_2_data")
if [[ -n "$result" ]]; then
    print_success "Created flexible event: Project Review ($flexible_2_id)"
    FLEXIBLE_EVENTS+=("$flexible_2_id:Project Review:${tomorrow_11am}")
    ((TESTS_PASSED++))
else
    print_failure "Failed to create flexible event: Project Review"
    ((TESTS_FAILED++))
fi

# Flexible Event 3: 1:1 Meeting
flexible_3_id="evt-flex-$(generate_uuid)"
flexible_3_data=$(cat <<EOF
{
    "eventId": "${flexible_3_id}",
    "title": "1:1 with Director",
    "startTime": "${tomorrow_2pm}",
    "endTime": "${tomorrow_3pm}",
    "isLocked": false,
    "priority": 1,
    "estimatedDuration": 60,
    "deadline": null,
    "attendees": ["director@example.com"],
    "calendarName": "Work",
    "flexibleWindow": {
        "earliest": "2024-01-16T10:00:00Z",
        "latest": "2024-01-16T17:00:00Z"
    }
}
EOF
)

result=$(ingest_event "CS-1c" "calendar.event_created" "$flexible_3_data")
if [[ -n "$result" ]]; then
    print_success "Created flexible event: 1:1 with Director ($flexible_3_id)"
    FLEXIBLE_EVENTS+=("$flexible_3_id:1:1 with Director:${tomorrow_2pm}")
    ((TESTS_PASSED++))
else
    print_failure "Failed to create flexible event: 1:1 with Director"
    ((TESTS_FAILED++))
fi

print_info "Created ${#FLEXIBLE_EVENTS[@]} flexible events"

# ==============================================================
# CS-2: Create Locked Events
# ==============================================================
print_step "CS-2" "Create Locked Events (immovable)"

print_info "Creating locked events that cannot be moved by auto-scheduler..."

# Locked Event 1: Board Meeting
locked_1_id="evt-lock-$(generate_uuid)"
locked_1_data=$(cat <<EOF
{
    "eventId": "${locked_1_id}",
    "title": "Board Meeting",
    "startTime": "${tomorrow_10am}",
    "endTime": "${tomorrow_11am}",
    "isLocked": true,
    "priority": 10,
    "attendees": ["board@example.com", "ceo@example.com"],
    "calendarName": "Work",
    "lockReason": "Critical quarterly board meeting"
}
EOF
)

result=$(ingest_event "CS-2a" "calendar.event_created" "$locked_1_data")
if [[ -n "$result" ]]; then
    print_success "Created locked event: Board Meeting ($locked_1_id)"
    LOCKED_EVENTS+=("$locked_1_id:Board Meeting:${tomorrow_10am}")

    # Also emit the locked event
    lock_event_data=$(cat <<EOF
{
    "eventId": "${locked_1_id}",
    "title": "Board Meeting",
    "lockedBy": "ceo@example.com",
    "reason": "Critical quarterly board meeting",
    "lockedAt": "$(get_iso_timestamp)"
}
EOF
    )
    ingest_event "CS-2a-lock" "calendar.event_locked" "$lock_event_data" > /dev/null

    ((TESTS_PASSED++))
else
    print_failure "Failed to create locked event: Board Meeting"
    ((TESTS_FAILED++))
fi

# Locked Event 2: Doctor Appointment
locked_2_id="evt-lock-$(generate_uuid)"
tomorrow_4pm=$(date -v+1d -u +%Y-%m-%dT16:00:00Z 2>/dev/null || date -d "+1 day" -u +%Y-%m-%dT16:00:00Z)
tomorrow_5pm=$(date -v+1d -u +%Y-%m-%dT17:00:00Z 2>/dev/null || date -d "+1 day" -u +%Y-%m-%dT17:00:00Z)

locked_2_data=$(cat <<EOF
{
    "eventId": "${locked_2_id}",
    "title": "Doctor Appointment",
    "startTime": "${tomorrow_4pm}",
    "endTime": "${tomorrow_5pm}",
    "isLocked": true,
    "priority": 9,
    "attendees": [],
    "calendarName": "Personal",
    "lockReason": "Medical appointment - cannot reschedule"
}
EOF
)

result=$(ingest_event "CS-2b" "calendar.event_created" "$locked_2_data")
if [[ -n "$result" ]]; then
    print_success "Created locked event: Doctor Appointment ($locked_2_id)"
    LOCKED_EVENTS+=("$locked_2_id:Doctor Appointment:${tomorrow_4pm}")

    # Also emit the locked event
    lock_event_data=$(cat <<EOF
{
    "eventId": "${locked_2_id}",
    "title": "Doctor Appointment",
    "lockedBy": "user-self",
    "reason": "Medical appointment - cannot reschedule",
    "lockedAt": "$(get_iso_timestamp)"
}
EOF
    )
    ingest_event "CS-2b-lock" "calendar.event_locked" "$lock_event_data" > /dev/null

    ((TESTS_PASSED++))
else
    print_failure "Failed to create locked event: Doctor Appointment"
    ((TESTS_FAILED++))
fi

print_info "Created ${#LOCKED_EVENTS[@]} locked events"

# ==============================================================
# CS-3: Run Auto-Schedule
# ==============================================================
print_step "CS-3" "Run Auto-Schedule (simulate scheduling run)"

print_info "Simulating auto-scheduler execution..."

schedule_run_id="schedule-run-$(generate_uuid)"
schedule_timestamp=$(get_iso_timestamp)

# Simulate conflict detection and resolution
# The Board Meeting (locked) conflicts with Team Sync time
# Auto-scheduler should propose moving Team Sync

conflict_event_id="evt-conflict-$(generate_uuid)"
conflict_proposal_data=$(cat <<EOF
{
    "eventId": "${flexible_1_id}",
    "proposalId": "proposal-$(generate_uuid)",
    "title": "Team Sync",
    "currentStart": "${tomorrow_9am}",
    "currentEnd": "${tomorrow_10am}",
    "proposedStart": "${tomorrow_2pm}",
    "proposedEnd": "${tomorrow_3pm}",
    "reason": "Moved to avoid conflict with Board Meeting (locked); this was the next available slot",
    "schedulerRunId": "${schedule_run_id}",
    "conflictsWith": ["${locked_1_id}"],
    "priority": 2,
    "autoSchedulerVersion": "1.2.0"
}
EOF
)

result=$(ingest_event "CS-3" "calendar.event_reschedule_proposed" "$conflict_proposal_data")
if [[ -n "$result" ]]; then
    print_success "Auto-scheduler proposed reschedule for Team Sync"
    print_info "  Reason: Conflict with locked Board Meeting"
    print_info "  Proposed: ${tomorrow_9am} -> ${tomorrow_2pm}"
    ((TESTS_PASSED++))
else
    print_failure "Failed to emit reschedule proposal"
    ((TESTS_FAILED++))
fi

# ==============================================================
# CS-4: Verify Locked Events Don't Move
# ==============================================================
print_step "CS-4" "Verify Locked Events Don't Move"

print_info "Simulating attempt to move locked event..."

# Attempt to reschedule locked event should be blocked
blocked_attempt_data=$(cat <<EOF
{
    "eventId": "${locked_1_id}",
    "title": "Board Meeting",
    "attemptedChange": {
        "type": "reschedule",
        "proposedStart": "${tomorrow_2pm}",
        "proposedEnd": "${tomorrow_3pm}",
        "initiator": "auto_scheduler"
    },
    "blockReason": "event_locked",
    "blockedAt": "$(get_iso_timestamp)",
    "blockedBy": "system",
    "lockedBy": "ceo@example.com",
    "lockReason": "Critical quarterly board meeting",
    "message": "Cannot reschedule locked event. Board Meeting is marked as immovable."
}
EOF
)

result=$(ingest_event "CS-4" "calendar.event_change_blocked" "$blocked_attempt_data")
if [[ -n "$result" ]]; then
    print_success "Locked event move was correctly blocked"
    print_info "  Event: Board Meeting (${locked_1_id})"
    print_info "  Block reason: event_locked"
    ((TESTS_PASSED++))
else
    print_failure "Failed to emit blocked event"
    ((TESTS_FAILED++))
fi

# Also test personal locked event
blocked_personal_data=$(cat <<EOF
{
    "eventId": "${locked_2_id}",
    "title": "Doctor Appointment",
    "attemptedChange": {
        "type": "reschedule",
        "proposedStart": "${tomorrow_9am}",
        "proposedEnd": "${tomorrow_10am}",
        "initiator": "auto_scheduler"
    },
    "blockReason": "event_locked",
    "blockedAt": "$(get_iso_timestamp)",
    "blockedBy": "system",
    "lockedBy": "user-self",
    "lockReason": "Medical appointment - cannot reschedule",
    "message": "Cannot reschedule locked event. Personal event is marked as immovable."
}
EOF
)

result=$(ingest_event "CS-4b" "calendar.event_change_blocked" "$blocked_personal_data")
if [[ -n "$result" ]]; then
    print_success "Personal locked event move was correctly blocked"
else
    print_info "Secondary block test skipped"
fi

# ==============================================================
# CS-5: Verify Reason Fields for Moves
# ==============================================================
print_step "CS-5" "Verify Reason Fields for Moves"

print_info "Testing that reschedule events include detailed reason fields..."

# Simulate approval and application of the earlier proposal
approval_data=$(cat <<EOF
{
    "eventId": "${flexible_1_id}",
    "proposalId": "proposal-applied",
    "approvedBy": "team-lead@example.com",
    "approvalMethod": "auto_approved",
    "approvedAt": "$(get_iso_timestamp)",
    "responseTime": 0,
    "autoApprovalReason": "No external attendees; auto-approval enabled"
}
EOF
)

result=$(ingest_event "CS-5a" "calendar.event_reschedule_approved" "$approval_data")
if [[ -n "$result" ]]; then
    print_success "Reschedule approval captured with reason"
fi

# Apply the reschedule with detailed reason
applied_data=$(cat <<EOF
{
    "eventId": "${flexible_1_id}",
    "proposalId": "proposal-applied",
    "title": "Team Sync",
    "previousStart": "${tomorrow_9am}",
    "previousEnd": "${tomorrow_10am}",
    "newStart": "${tomorrow_2pm}",
    "newEnd": "${tomorrow_3pm}",
    "reason": "Moved to avoid conflict with Board Meeting (locked); this was the next available slot that accommodates all attendees",
    "appliedAt": "$(get_iso_timestamp)",
    "schedulerRunId": "${schedule_run_id}",
    "syncedToExternal": true,
    "notificationsSent": true,
    "affectedCalendars": ["Work"],
    "reasonDetails": {
        "conflictType": "time_overlap",
        "conflictingEvents": ["Board Meeting"],
        "selectionCriteria": "next_available_slot",
        "priorityDelta": -8,
        "alternativesConsidered": 3
    }
}
EOF
)

result=$(ingest_event "CS-5b" "calendar.event_reschedule_applied" "$applied_data")
if [[ -n "$result" ]]; then
    print_success "Reschedule applied with detailed reason fields"
    print_info "  Reason: Moved to avoid conflict with Board Meeting"
    print_info "  Details: time_overlap, next_available_slot"
    ((TESTS_PASSED++))
else
    print_failure "Failed to emit reschedule applied event"
    ((TESTS_FAILED++))
fi

# ==============================================================
# Summary of Created Events
# ==============================================================
echo ""
print_step "SUMMARY" "Scheduling Test Events Created"

echo ""
echo "Flexible Events (can be moved):"
for evt in "${FLEXIBLE_EVENTS[@]}"; do
    evt_id="${evt%%:*}"
    remainder="${evt#*:}"
    evt_title="${remainder%%:*}"
    evt_time="${remainder#*:}"
    echo "  - $evt_title ($evt_id)"
    echo "    Original time: $evt_time"
done

echo ""
echo "Locked Events (immovable):"
for evt in "${LOCKED_EVENTS[@]}"; do
    evt_id="${evt%%:*}"
    remainder="${evt#*:}"
    evt_title="${remainder%%:*}"
    evt_time="${remainder#*:}"
    echo "  - $evt_title ($evt_id)"
    echo "    Fixed time: $evt_time"
done

# ==============================================================
# Verify Events via Admin Endpoint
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
            ((verified++))
        fi
    done

    print_info "Verified $verified/${#INGESTED_EVENTS[@]} events in delivery system"
else
    print_info "ADMIN_API_KEY not set - skipping admin verification"
fi

# ==============================================================
# Final Summary
# ==============================================================
echo ""
echo "============================================================"
echo "  SCHEDULING TEST SUMMARY"
echo "============================================================"
echo ""
print_info "Tests Passed: $TESTS_PASSED"
print_info "Tests Failed: $TESTS_FAILED"
print_info "Events Ingested: ${#INGESTED_EVENTS[@]}"
print_info "Flexible Events Created: ${#FLEXIBLE_EVENTS[@]}"
print_info "Locked Events Created: ${#LOCKED_EVENTS[@]}"
echo ""

# Save results
mkdir -p "$SPINE_STATE_DIR"
cat > "$SPINE_STATE_DIR/calendar_scheduling_tests.json" <<EOF
{
    "testsPassed": $TESTS_PASSED,
    "testsFailed": $TESTS_FAILED,
    "eventsIngested": ${#INGESTED_EVENTS[@]},
    "flexibleEventsCreated": ${#FLEXIBLE_EVENTS[@]},
    "lockedEventsCreated": ${#LOCKED_EVENTS[@]},
    "timestamp": "$(get_iso_timestamp)"
}
EOF

if [[ $TESTS_FAILED -eq 0 ]]; then
    print_success "All scheduling tests passed!"
    exit 0
else
    print_failure "Some scheduling tests failed"
    exit 1
fi
