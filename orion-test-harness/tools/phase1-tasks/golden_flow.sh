#!/bin/bash
#
# Tasks App Window E - Golden Flow Tests
# Tests: TASK-1 (Session), TASK-2 (Create), TASK-3 (Update), TASK-4 (Complete)
#
# Emits events with traceId: tasks-test-YYYYMMDD-<short>
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/http.sh"
load_env

echo ""
echo "============================================================"
echo "  TASKS APP - WINDOW E GOLDEN FLOW TEST"
echo "  Tests: TASK-1, TASK-2, TASK-3, TASK-4"
echo "============================================================"
echo ""

# Generate trace ID for this test run (format: tasks-test-YYYYMMDD-<short>)
SHORT_ID=$(generate_uuid | cut -c1-4)
TRACE_ID="tasks-test-$(date +%Y%m%d)-${SHORT_ID}"
echo "TraceId: $TRACE_ID"
echo ""

# Track results
TESTS_PASSED=0
TESTS_FAILED=0
TOTAL_EVENTS=0

# Generate IDs for use across tests
TASK_ID="task-$(generate_uuid)"
SESSION_ID="session-$(generate_uuid)"

# ==============================================================
# TASK-1: Launch + Session (session_started)
# ==============================================================
print_step "TASK-1" "Launch + Session (tasks.session_started)"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - cannot run authenticated tests"
    print_info "Set CLERK_JWT in tools/.env to enable auth tests"
    ((TESTS_FAILED++))
else
    print_info "Emitting tasks.session_started event..."

    session_event_id=$(generate_uuid)
    timestamp=$(get_iso_timestamp)

    session_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${session_event_id}",
            "type": "tasks.session_started",
            "category": "tasks",
            "timestamp": "${timestamp}",
            "source": "tasks-window-e-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "sessionId": "${SESSION_ID}",
                "deviceId": "test-device-001",
                "platform": "macos",
                "appVersion": "1.0.0"
            },
            "metadata": {
                "testRun": true,
                "testId": "TASK-1",
                "windowE": true
            }
        }
    ]
}
EOF
    )

    response=$(http_post "$PATH_EVENTS_INGEST" "$session_body")
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
        print_success "tasks.session_started event ingested (ID: $session_event_id)"
        print_info "  -> sessionId: $SESSION_ID"
        print_info "  -> deviceId: test-device-001"
        print_info "  -> platform: macos"
        store_event_id "tasks" "$session_event_id"
        ((TESTS_PASSED++))
        ((TOTAL_EVENTS++))
    else
        print_failure "Failed to ingest session_started event (status: $status)"
        body=$(get_body "$response")
        print_info "Response: $body"
        ((TESTS_FAILED++))
    fi
fi

# ==============================================================
# TASK-2: Create Task (task_created)
# ==============================================================
print_step "TASK-2" "Create Task with title, due date, priority (tasks.task_created)"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - skipping create test"
    ((TESTS_FAILED++))
else
    print_info "Emitting tasks.task_created event..."

    # Calculate due date (3 days from now)
    due_date=$(date -v+3d -u +%Y-%m-%dT17:00:00Z 2>/dev/null || date -d "+3 days" -u +%Y-%m-%dT17:00:00Z)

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
                "title": "Test Task - Window E",
                "description": "Task created by Window E golden flow test",
                "dueDate": "${due_date}",
                "priority": "high",
                "tags": ["window-e", "golden-flow"],
                "createdAt": "${task_timestamp}"
            },
            "metadata": {
                "testRun": true,
                "testId": "TASK-2",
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
        print_info "  -> title: 'Test Task - Window E'"
        print_info "  -> dueDate: $due_date"
        print_info "  -> priority: high"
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
# TASK-3: Update Task (task_updated)
# ==============================================================
print_step "TASK-3" "Update Task - change title, add note (tasks.task_updated)"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - skipping update test"
    ((TESTS_FAILED++))
else
    print_info "Emitting tasks.task_updated event..."

    update_event_id=$(generate_uuid)
    update_timestamp=$(get_iso_timestamp)

    update_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${update_event_id}",
            "type": "tasks.task_updated",
            "category": "tasks",
            "timestamp": "${update_timestamp}",
            "source": "tasks-window-e-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "taskId": "${TASK_ID}",
                "changes": {
                    "title": "Updated Test Task - Window E",
                    "note": "This is a test note added during update"
                },
                "updatedAt": "${update_timestamp}"
            },
            "metadata": {
                "testRun": true,
                "testId": "TASK-3",
                "windowE": true
            }
        }
    ]
}
EOF
    )

    response=$(http_post "$PATH_EVENTS_INGEST" "$update_body")
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
        print_success "tasks.task_updated event ingested (ID: $update_event_id)"
        print_info "  -> taskId: $TASK_ID"
        print_info "  -> changes.title: 'Updated Test Task - Window E'"
        print_info "  -> changes.note: 'This is a test note added during update'"
        store_event_id "tasks" "$update_event_id"
        ((TESTS_PASSED++))
        ((TOTAL_EVENTS++))
    else
        print_failure "Failed to ingest task_updated event (status: $status)"
        body=$(get_body "$response")
        print_info "Response: $body"
        ((TESTS_FAILED++))
    fi
fi

# ==============================================================
# TASK-4: Complete Task (task_completed)
# ==============================================================
print_step "TASK-4" "Complete Task (tasks.task_completed)"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - skipping completion test"
    ((TESTS_FAILED++))
else
    print_info "Emitting tasks.task_completed event..."

    completed_event_id=$(generate_uuid)
    completed_at=$(get_iso_timestamp)

    completed_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${completed_event_id}",
            "type": "tasks.task_completed",
            "category": "tasks",
            "timestamp": "${completed_at}",
            "source": "tasks-window-e-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "taskId": "${TASK_ID}",
                "completedAt": "${completed_at}",
                "completedBy": "test-user"
            },
            "metadata": {
                "testRun": true,
                "testId": "TASK-4",
                "windowE": true
            }
        }
    ]
}
EOF
    )

    response=$(http_post "$PATH_EVENTS_INGEST" "$completed_body")
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
        print_success "tasks.task_completed event ingested (ID: $completed_event_id)"
        print_info "  -> taskId: $TASK_ID"
        print_info "  -> completedAt: $completed_at"
        print_info "  -> completedBy: test-user"
        store_event_id "tasks" "$completed_event_id"
        ((TESTS_PASSED++))
        ((TOTAL_EVENTS++))
    else
        print_failure "Failed to ingest task_completed event (status: $status)"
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
echo "  WINDOW E GOLDEN FLOW TEST SUMMARY"
echo "============================================================"
echo ""
print_info "Tests Passed: $TESTS_PASSED / 4"
print_info "Total Events Ingested: $TOTAL_EVENTS / 4"
print_info "TraceId: $TRACE_ID"
print_info "TaskId: $TASK_ID"
print_info "SessionId: $SESSION_ID"
echo ""

# Save results
mkdir -p "$SPINE_STATE_DIR"
cat > "$SPINE_STATE_DIR/window_e_golden_flow.json" <<EOF
{
    "testsPassed": $TESTS_PASSED,
    "testsFailed": $TESTS_FAILED,
    "totalEvents": $TOTAL_EVENTS,
    "expectedEvents": 4,
    "traceId": "$TRACE_ID",
    "taskId": "$TASK_ID",
    "sessionId": "$SESSION_ID",
    "tests": {
        "TASK-1": "session_started",
        "TASK-2": "task_created",
        "TASK-3": "task_updated",
        "TASK-4": "task_completed"
    },
    "timestamp": "$(get_iso_timestamp)"
}
EOF

if [[ $TESTS_PASSED -eq 4 && $TOTAL_EVENTS -eq 4 ]]; then
    print_success "All Window E golden flow tests passed!"
    echo ""
    echo "Events emitted:"
    echo "  [x] TASK-1: tasks.session_started"
    echo "  [x] TASK-2: tasks.task_created (title, dueDate, priority)"
    echo "  [x] TASK-3: tasks.task_updated (title change, note added)"
    echo "  [x] TASK-4: tasks.task_completed"
    exit 0
else
    print_failure "Some Window E golden flow tests failed"
    exit 1
fi
