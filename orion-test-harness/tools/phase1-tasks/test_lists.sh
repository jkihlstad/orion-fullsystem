#!/bin/bash
#
# Tasks App Window E - Lists/Folders Tests
# Tests: LIST-1 (Create List), LIST-2 (Create Task in List)
#
# Verifies list_created event and task includes list reference
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/http.sh"
load_env

echo ""
echo "============================================================"
echo "  TASKS APP - WINDOW E LISTS/FOLDERS TESTS"
echo "  Tests: LIST-1 (Create List), LIST-2 (Create Task in List)"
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
LIST_ID="list-$(generate_uuid)"
TASK_ID="task-$(generate_uuid)"

# ==============================================================
# LIST-1: Create List "Work" (list_created)
# ==============================================================
print_step "LIST-1" "Create List 'Work' (tasks.list_created)"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - cannot run authenticated tests"
    print_info "Set CLERK_JWT in tools/.env to enable auth tests"
    ((TESTS_FAILED++))
else
    print_info "Emitting tasks.list_created event..."

    list_event_id=$(generate_uuid)
    timestamp=$(get_iso_timestamp)

    list_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${list_event_id}",
            "type": "tasks.list_created",
            "category": "tasks",
            "timestamp": "${timestamp}",
            "source": "tasks-window-e-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "listId": "${LIST_ID}",
                "name": "Work",
                "color": "#4A90D9",
                "icon": "briefcase",
                "createdAt": "${timestamp}"
            },
            "metadata": {
                "testRun": true,
                "testId": "LIST-1",
                "windowE": true
            }
        }
    ]
}
EOF
    )

    response=$(http_post "$PATH_EVENTS_INGEST" "$list_body")
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
        print_success "tasks.list_created event ingested (ID: $list_event_id)"
        print_info "  -> listId: $LIST_ID"
        print_info "  -> name: 'Work'"
        print_info "  -> color: #4A90D9"
        store_event_id "tasks" "$list_event_id"
        ((TESTS_PASSED++))
        ((TOTAL_EVENTS++))
    else
        print_failure "Failed to ingest list_created event (status: $status)"
        body=$(get_body "$response")
        print_info "Response: $body"
        ((TESTS_FAILED++))
    fi
fi

# ==============================================================
# LIST-2: Create Task in List (task_created with listId)
# ==============================================================
print_step "LIST-2" "Create Task in List 'Work' (tasks.task_created with listId)"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - skipping task creation test"
    ((TESTS_FAILED++))
else
    print_info "Emitting tasks.task_created event with listId reference..."

    # Calculate due date (5 days from now)
    due_date=$(date -v+5d -u +%Y-%m-%dT17:00:00Z 2>/dev/null || date -d "+5 days" -u +%Y-%m-%dT17:00:00Z)

    task_event_id=$(generate_uuid)
    task_timestamp=$(get_iso_timestamp)

    task_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${task_event_id}",
            "type": "tasks.task_created",
            "category": "tasks",
            "timestamp": "${task_timestamp}",
            "source": "tasks-window-e-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "taskId": "${TASK_ID}",
                "title": "Work Task - Window E",
                "description": "Task created in Work list by Window E test",
                "dueDate": "${due_date}",
                "priority": "medium",
                "listId": "${LIST_ID}",
                "tags": ["work", "window-e"],
                "createdAt": "${task_timestamp}"
            },
            "metadata": {
                "testRun": true,
                "testId": "LIST-2",
                "windowE": true
            }
        }
    ]
}
EOF
    )

    response=$(http_post "$PATH_EVENTS_INGEST" "$task_body")
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
        print_success "tasks.task_created event ingested (ID: $task_event_id)"
        print_info "  -> taskId: $TASK_ID"
        print_info "  -> title: 'Work Task - Window E'"
        print_info "  -> listId: $LIST_ID (references Work list)"
        print_info "  -> dueDate: $due_date"
        print_info "  -> priority: medium"
        store_event_id "tasks" "$task_event_id"
        ((TESTS_PASSED++))
        ((TOTAL_EVENTS++))
    else
        print_failure "Failed to ingest task_created event (status: $status)"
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
echo "  WINDOW E LISTS TESTS SUMMARY"
echo "============================================================"
echo ""
print_info "Tests Passed: $TESTS_PASSED / 2"
print_info "Total Events Ingested: $TOTAL_EVENTS / 2"
print_info "TraceId: $TRACE_ID"
print_info "ListId: $LIST_ID"
print_info "TaskId: $TASK_ID"
echo ""

# Save results
mkdir -p "$SPINE_STATE_DIR"
cat > "$SPINE_STATE_DIR/window_e_lists.json" <<EOF
{
    "testsPassed": $TESTS_PASSED,
    "testsFailed": $TESTS_FAILED,
    "totalEvents": $TOTAL_EVENTS,
    "expectedEvents": 2,
    "traceId": "$TRACE_ID",
    "listId": "$LIST_ID",
    "taskId": "$TASK_ID",
    "tests": {
        "LIST-1": "list_created",
        "LIST-2": "task_created_with_listId"
    },
    "timestamp": "$(get_iso_timestamp)"
}
EOF

if [[ $TESTS_PASSED -eq 2 && $TOTAL_EVENTS -eq 2 ]]; then
    print_success "All Window E lists tests passed!"
    echo ""
    echo "Events emitted:"
    echo "  [x] LIST-1: tasks.list_created (name: Work)"
    echo "  [x] LIST-2: tasks.task_created (listId references Work list)"
    exit 0
else
    print_failure "Some Window E lists tests failed"
    exit 1
fi
