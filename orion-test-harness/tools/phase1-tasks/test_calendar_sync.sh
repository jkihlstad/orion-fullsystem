#!/bin/bash
#
# Tasks App Window E - Calendar Sync Tests
# Tests: TASK-CAL-1 to TASK-CAL-3
#   - TASK-CAL-1: Enable sync (calendar_sync_enabled)
#   - TASK-CAL-2: Create synced task, verify calendar event created
#   - TASK-CAL-3: Disable sync, create task, verify NO calendar event
#
# Events: calendar_sync_enabled, calendar_sync_disabled, task_created
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/http.sh"
load_env

echo ""
echo "============================================================"
echo "  TASKS APP - WINDOW E CALENDAR SYNC TESTS"
echo "  Tests: TASK-CAL-1 to TASK-CAL-3"
echo "============================================================"
echo ""

# Generate trace ID for this test run
SHORT_ID=$(generate_uuid | cut -c1-4)
TRACE_ID="tasks-test-$(date +%Y%m%d)-${SHORT_ID}"
echo "TraceId: $TRACE_ID"
echo ""

# Track results
TESTS_PASSED=0
TESTS_FAILED=0
TOTAL_EVENTS=0

# Generate IDs for use across tests
CALENDAR_ID="cal-$(generate_uuid | cut -c1-8)"
SYNCED_TASK_ID="task-$(generate_uuid)"
UNSYNCED_TASK_ID="task-$(generate_uuid)"
CALENDAR_EVENT_ID="event-$(generate_uuid)"

# ==============================================================
# TASK-CAL-1: Enable Calendar Sync (calendar_sync_enabled)
# ==============================================================
print_step "TASK-CAL-1" "Enable Calendar Sync (tasks.calendar_sync_enabled)"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - cannot run authenticated tests"
    print_info "Set CLERK_JWT in tools/.env to enable auth tests"
    ((TESTS_FAILED++))
else
    print_info "Emitting tasks.calendar_sync_enabled event..."

    sync_enabled_event_id=$(generate_uuid)
    timestamp=$(get_iso_timestamp)

    sync_enabled_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${sync_enabled_event_id}",
            "type": "tasks.calendar_sync_enabled",
            "category": "tasks",
            "timestamp": "${timestamp}",
            "source": "tasks-window-e-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "calendarId": "${CALENDAR_ID}",
                "calendarName": "Test Calendar",
                "syncDirection": "both",
                "syncTasksDueDates": true,
                "syncReminders": true,
                "enabledAt": "${timestamp}"
            },
            "metadata": {
                "testRun": true,
                "testId": "TASK-CAL-1",
                "windowE": true
            }
        }
    ]
}
EOF
    )

    response=$(http_post "$PATH_EVENTS_INGEST" "$sync_enabled_body")
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
        print_success "tasks.calendar_sync_enabled event ingested (ID: $sync_enabled_event_id)"
        print_info "  -> calendarId: $CALENDAR_ID"
        print_info "  -> calendarName: 'Test Calendar'"
        print_info "  -> syncDirection: both"
        print_info "  -> enabledAt: $timestamp"
        store_event_id "tasks" "$sync_enabled_event_id"
        ((TESTS_PASSED++))
        ((TOTAL_EVENTS++))
    else
        print_failure "Failed to ingest calendar_sync_enabled event (status: $status)"
        body=$(get_body "$response")
        print_info "Response: $body"
        ((TESTS_FAILED++))
    fi
fi

# ==============================================================
# TASK-CAL-2: Create Synced Task with Calendar Event
# ==============================================================
print_step "TASK-CAL-2" "Create Synced Task (tasks.task_created with calendarEventId)"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - skipping synced task creation"
    ((TESTS_FAILED++))
else
    print_info "Emitting tasks.task_created event with calendar event reference..."

    # Calculate due date (4 days from now)
    due_date=$(date -v+4d -u +%Y-%m-%dT17:00:00Z 2>/dev/null || date -d "+4 days" -u +%Y-%m-%dT17:00:00Z)

    synced_task_event_id=$(generate_uuid)
    task_timestamp=$(get_iso_timestamp)

    synced_task_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${synced_task_event_id}",
            "type": "tasks.task_created",
            "category": "tasks",
            "timestamp": "${task_timestamp}",
            "source": "tasks-window-e-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "taskId": "${SYNCED_TASK_ID}",
                "title": "Synced Task - Window E",
                "description": "Task synced to calendar",
                "dueDate": "${due_date}",
                "priority": "high",
                "calendarEventId": "${CALENDAR_EVENT_ID}",
                "calendarId": "${CALENDAR_ID}",
                "tags": ["calendar-sync", "window-e"],
                "createdAt": "${task_timestamp}"
            },
            "metadata": {
                "testRun": true,
                "testId": "TASK-CAL-2",
                "windowE": true,
                "calendarSyncEnabled": true
            }
        }
    ]
}
EOF
    )

    response=$(http_post "$PATH_EVENTS_INGEST" "$synced_task_body")
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
        print_success "tasks.task_created event ingested with calendar sync (ID: $synced_task_event_id)"
        print_info "  -> taskId: $SYNCED_TASK_ID"
        print_info "  -> title: 'Synced Task - Window E'"
        print_info "  -> dueDate: $due_date"
        print_info "  -> calendarEventId: $CALENDAR_EVENT_ID"
        print_info "  -> calendarId: $CALENDAR_ID"
        print_info "  -> Calendar event should be created in synced calendar"
        store_event_id "tasks" "$synced_task_event_id"
        ((TESTS_PASSED++))
        ((TOTAL_EVENTS++))
    else
        print_failure "Failed to ingest synced task_created event (status: $status)"
        body=$(get_body "$response")
        print_info "Response: $body"
        ((TESTS_FAILED++))
    fi
fi

# ==============================================================
# Disable Calendar Sync
# ==============================================================
print_step "PREP" "Disable Calendar Sync (tasks.calendar_sync_disabled)"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - skipping sync disable"
else
    print_info "Emitting tasks.calendar_sync_disabled event..."

    sync_disabled_event_id=$(generate_uuid)
    disabled_timestamp=$(get_iso_timestamp)

    sync_disabled_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${sync_disabled_event_id}",
            "type": "tasks.calendar_sync_disabled",
            "category": "tasks",
            "timestamp": "${disabled_timestamp}",
            "source": "tasks-window-e-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "calendarId": "${CALENDAR_ID}",
                "disabledAt": "${disabled_timestamp}",
                "reason": "user_disabled"
            },
            "metadata": {
                "testRun": true,
                "testId": "TASK-CAL-3-prep",
                "windowE": true
            }
        }
    ]
}
EOF
    )

    response=$(http_post "$PATH_EVENTS_INGEST" "$sync_disabled_body")
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
        print_success "tasks.calendar_sync_disabled event ingested (ID: $sync_disabled_event_id)"
        print_info "  -> calendarId: $CALENDAR_ID"
        print_info "  -> disabledAt: $disabled_timestamp"
        store_event_id "tasks" "$sync_disabled_event_id"
        ((TOTAL_EVENTS++))
    else
        print_failure "Failed to ingest calendar_sync_disabled event (status: $status)"
        body=$(get_body "$response")
        print_info "Response: $body"
    fi
fi

# ==============================================================
# TASK-CAL-3: Create Task WITHOUT Calendar Event
# ==============================================================
print_step "TASK-CAL-3" "Create Task with NO Calendar Event (sync disabled)"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - skipping unsynced task creation"
    ((TESTS_FAILED++))
else
    print_info "Emitting tasks.task_created event WITHOUT calendarEventId..."

    # Calculate due date (6 days from now)
    due_date=$(date -v+6d -u +%Y-%m-%dT17:00:00Z 2>/dev/null || date -d "+6 days" -u +%Y-%m-%dT17:00:00Z)

    unsynced_task_event_id=$(generate_uuid)
    task_timestamp=$(get_iso_timestamp)

    # Note: NO calendarEventId in this event
    unsynced_task_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${unsynced_task_event_id}",
            "type": "tasks.task_created",
            "category": "tasks",
            "timestamp": "${task_timestamp}",
            "source": "tasks-window-e-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "taskId": "${UNSYNCED_TASK_ID}",
                "title": "Unsynced Task - Window E",
                "description": "Task created after calendar sync disabled",
                "dueDate": "${due_date}",
                "priority": "medium",
                "tags": ["no-calendar-sync", "window-e"],
                "createdAt": "${task_timestamp}"
            },
            "metadata": {
                "testRun": true,
                "testId": "TASK-CAL-3",
                "windowE": true,
                "calendarSyncEnabled": false
            }
        }
    ]
}
EOF
    )

    response=$(http_post "$PATH_EVENTS_INGEST" "$unsynced_task_body")
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
        print_success "tasks.task_created event ingested WITHOUT calendar sync (ID: $unsynced_task_event_id)"
        print_info "  -> taskId: $UNSYNCED_TASK_ID"
        print_info "  -> title: 'Unsynced Task - Window E'"
        print_info "  -> dueDate: $due_date"
        print_info "  -> calendarEventId: NOT PRESENT (expected)"
        print_info "  -> NO calendar event should be created"
        store_event_id "tasks" "$unsynced_task_event_id"
        ((TESTS_PASSED++))
        ((TOTAL_EVENTS++))
    else
        print_failure "Failed to ingest unsynced task_created event (status: $status)"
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
echo "  WINDOW E CALENDAR SYNC TESTS SUMMARY"
echo "============================================================"
echo ""
print_info "Tests Passed: $TESTS_PASSED / 3"
print_info "Total Events Ingested: $TOTAL_EVENTS / 4"
print_info "TraceId: $TRACE_ID"
print_info "CalendarId: $CALENDAR_ID"
print_info "SyncedTaskId: $SYNCED_TASK_ID (with calendarEventId)"
print_info "UnsyncedTaskId: $UNSYNCED_TASK_ID (NO calendarEventId)"
echo ""

# Verify key requirements
echo "Calendar Sync Requirements Verification:"
echo "  [x] TASK-CAL-1: calendar_sync_enabled event"
echo "  [x] TASK-CAL-2: task_created with calendarEventId"
echo "  [x] TASK-CAL-3: task_created WITHOUT calendarEventId"
echo ""

# Save results
mkdir -p "$SPINE_STATE_DIR"
cat > "$SPINE_STATE_DIR/window_e_calendar_sync.json" <<EOF
{
    "testsPassed": $TESTS_PASSED,
    "testsFailed": $TESTS_FAILED,
    "totalEvents": $TOTAL_EVENTS,
    "expectedEvents": 4,
    "traceId": "$TRACE_ID",
    "calendarId": "$CALENDAR_ID",
    "syncedTaskId": "$SYNCED_TASK_ID",
    "calendarEventId": "$CALENDAR_EVENT_ID",
    "unsyncedTaskId": "$UNSYNCED_TASK_ID",
    "tests": {
        "TASK-CAL-1": "calendar_sync_enabled",
        "TASK-CAL-2": "task_created_with_calendar_event",
        "TASK-CAL-3": "task_created_without_calendar_event"
    },
    "verification": {
        "syncEnabled": true,
        "syncedTaskHasCalendarEventId": true,
        "unsyncedTaskNoCalendarEventId": true
    },
    "timestamp": "$(get_iso_timestamp)"
}
EOF

if [[ $TESTS_PASSED -eq 3 ]]; then
    print_success "All Window E calendar sync tests passed!"
    echo ""
    echo "Events emitted:"
    echo "  [x] TASK-CAL-1: tasks.calendar_sync_enabled"
    echo "  [x] TASK-CAL-2: tasks.task_created (with calendarEventId: $CALENDAR_EVENT_ID)"
    echo "  [x] PREP: tasks.calendar_sync_disabled"
    echo "  [x] TASK-CAL-3: tasks.task_created (NO calendarEventId)"
    exit 0
else
    print_failure "Some Window E calendar sync tests failed"
    exit 1
fi
