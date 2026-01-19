#!/bin/bash
#
# Tasks App Event Tests
# Tests all 12+ tasks event types for proper emission and payload structure
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../../lib/http.sh"

# Test configuration
TEST_NAME="Tasks Events"
PASSED=0
FAILED=0

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log_info() {
    echo -e "${YELLOW}[INFO]${NC} $1"
}

log_pass() {
    echo -e "${GREEN}[PASS]${NC} $1"
    ((PASSED++))
}

log_fail() {
    echo -e "${RED}[FAIL]${NC} $1"
    ((FAILED++))
}

# Helper to validate event structure
validate_event() {
    local event_type="$1"
    local required_fields="$2"
    local event_data="$3"

    local actual_type
    actual_type=$(echo "$event_data" | jq -r '.eventType')

    if [[ "$actual_type" != "$event_type" ]]; then
        return 1
    fi

    # Check required fields in payload
    for field in $required_fields; do
        local value
        value=$(echo "$event_data" | jq -r ".payload.${field}")
        if [[ -z "$value" || "$value" == "null" ]]; then
            return 1
        fi
    done

    return 0
}

# ==============================================================================
# Event: tasks.session_started
# ==============================================================================
test_event_session_started() {
    log_info "Testing tasks.session_started event..."

    local response
    response=$(http_post "/api/v1/auth/silent" "{
        \"userId\": \"${ORION_TEST_USER}\",
        \"deviceId\": \"test-device-events\"
    }")

    sleep 1

    local event
    event=$(http_get "/api/v1/events/latest?type=tasks.session_started")

    if validate_event "tasks.session_started" "userId timestamp deviceId" "$event"; then
        log_pass "tasks.session_started: Event emitted with correct payload"
    else
        log_fail "tasks.session_started: Event missing or malformed"
    fi
}

# ==============================================================================
# Event: tasks.list_created
# ==============================================================================
test_event_list_created() {
    log_info "Testing tasks.list_created event..."

    local response
    response=$(http_post "/api/v1/tasks/lists" "{
        \"name\": \"Event Test List\",
        \"color\": \"#FF5733\",
        \"icon\": \"folder\"
    }")

    local list_id
    list_id=$(echo "$response" | jq -r '.listId')
    export TEST_LIST_ID="$list_id"

    sleep 1

    local event
    event=$(http_get "/api/v1/events/latest?type=tasks.list_created&listId=${list_id}")

    if validate_event "tasks.list_created" "listId name color icon" "$event"; then
        log_pass "tasks.list_created: Event emitted with correct payload"
    else
        log_fail "tasks.list_created: Event missing or malformed"
    fi
}

# ==============================================================================
# Event: tasks.task_created
# ==============================================================================
test_event_task_created() {
    log_info "Testing tasks.task_created event..."

    local response
    response=$(http_post "/api/v1/tasks" "{
        \"title\": \"Event Test Task\",
        \"dueDate\": \"2024-12-31T10:00:00Z\",
        \"priority\": \"medium\",
        \"tags\": [\"event-test\"],
        \"listId\": \"${TEST_LIST_ID:-inbox}\"
    }")

    local task_id
    task_id=$(echo "$response" | jq -r '.taskId')
    export TEST_TASK_ID="$task_id"

    sleep 1

    local event
    event=$(http_get "/api/v1/events/latest?type=tasks.task_created&taskId=${task_id}")

    if validate_event "tasks.task_created" "taskId title dueDate priority" "$event"; then
        log_pass "tasks.task_created: Event emitted with correct payload"
    else
        log_fail "tasks.task_created: Event missing or malformed"
    fi
}

# ==============================================================================
# Event: tasks.task_updated
# ==============================================================================
test_event_task_updated() {
    log_info "Testing tasks.task_updated event..."

    if [[ -z "${TEST_TASK_ID:-}" ]]; then
        log_fail "tasks.task_updated: No test task available"
        return
    fi

    local response
    response=$(http_patch "/api/v1/tasks/${TEST_TASK_ID}" "{
        \"title\": \"Updated Event Test Task\",
        \"priority\": \"high\"
    }")

    sleep 1

    local event
    event=$(http_get "/api/v1/events/latest?type=tasks.task_updated&taskId=${TEST_TASK_ID}")

    if validate_event "tasks.task_updated" "taskId changedFields" "$event"; then
        log_pass "tasks.task_updated: Event emitted with correct payload"
    else
        log_fail "tasks.task_updated: Event missing or malformed"
    fi
}

# ==============================================================================
# Event: tasks.subtask_created
# ==============================================================================
test_event_subtask_created() {
    log_info "Testing tasks.subtask_created event..."

    if [[ -z "${TEST_TASK_ID:-}" ]]; then
        log_fail "tasks.subtask_created: No test task available"
        return
    fi

    local response
    response=$(http_post "/api/v1/tasks/${TEST_TASK_ID}/subtasks" "{
        \"title\": \"Event Test Subtask\"
    }")

    local subtask_id
    subtask_id=$(echo "$response" | jq -r '.subtaskId')
    export TEST_SUBTASK_ID="$subtask_id"

    sleep 1

    local event
    event=$(http_get "/api/v1/events/latest?type=tasks.subtask_created&subtaskId=${subtask_id}")

    if validate_event "tasks.subtask_created" "subtaskId parentTaskId title" "$event"; then
        log_pass "tasks.subtask_created: Event emitted with correct payload"
    else
        log_fail "tasks.subtask_created: Event missing or malformed"
    fi
}

# ==============================================================================
# Event: tasks.subtask_completed
# ==============================================================================
test_event_subtask_completed() {
    log_info "Testing tasks.subtask_completed event..."

    if [[ -z "${TEST_SUBTASK_ID:-}" ]]; then
        log_fail "tasks.subtask_completed: No test subtask available"
        return
    fi

    local response
    response=$(http_patch "/api/v1/tasks/${TEST_TASK_ID}/subtasks/${TEST_SUBTASK_ID}" "{
        \"completed\": true
    }")

    sleep 1

    local event
    event=$(http_get "/api/v1/events/latest?type=tasks.subtask_completed&subtaskId=${TEST_SUBTASK_ID}")

    if validate_event "tasks.subtask_completed" "subtaskId parentTaskId completedAt" "$event"; then
        log_pass "tasks.subtask_completed: Event emitted with correct payload"
    else
        log_fail "tasks.subtask_completed: Event missing or malformed"
    fi
}

# ==============================================================================
# Event: tasks.attachment_uploaded
# ==============================================================================
test_event_attachment_uploaded() {
    log_info "Testing tasks.attachment_uploaded event..."

    if [[ -z "${TEST_TASK_ID:-}" ]]; then
        log_fail "tasks.attachment_uploaded: No test task available"
        return
    fi

    # Create a test file and upload
    local test_file="/tmp/orion-test-attachment.txt"
    echo "Test attachment content" > "$test_file"

    local response
    response=$(http_upload "/api/v1/tasks/${TEST_TASK_ID}/attachments" "$test_file" "text/plain")

    local attachment_id
    attachment_id=$(echo "$response" | jq -r '.attachmentId')

    sleep 1

    local event
    event=$(http_get "/api/v1/events/latest?type=tasks.attachment_uploaded&attachmentId=${attachment_id}")

    if validate_event "tasks.attachment_uploaded" "taskId attachmentId blobRef mimeType" "$event"; then
        log_pass "tasks.attachment_uploaded: Event emitted with correct payload"
    else
        log_fail "tasks.attachment_uploaded: Event missing or malformed"
    fi

    rm -f "$test_file"
}

# ==============================================================================
# Event: tasks.ai_priority_generated
# ==============================================================================
test_event_ai_priority_generated() {
    log_info "Testing tasks.ai_priority_generated event..."

    local response
    response=$(http_post "/api/v1/tasks/ai/prioritize" "{
        \"scope\": \"all\",
        \"considerCalendar\": true
    }")

    sleep 2  # AI processing may take longer

    local event
    event=$(http_get "/api/v1/events/latest?type=tasks.ai_priority_generated")

    if validate_event "tasks.ai_priority_generated" "taskIds priorityOrder reasoning" "$event"; then
        log_pass "tasks.ai_priority_generated: Event emitted with correct payload"
    else
        log_fail "tasks.ai_priority_generated: Event missing or malformed"
    fi
}

# ==============================================================================
# Event: tasks.calendar_sync_enabled
# ==============================================================================
test_event_calendar_sync_enabled() {
    log_info "Testing tasks.calendar_sync_enabled event..."

    local response
    response=$(http_post "/api/v1/tasks/settings/calendar-sync" "{
        \"enabled\": true,
        \"calendarId\": \"primary\",
        \"syncScope\": \"all-with-due-dates\"
    }")

    sleep 1

    local event
    event=$(http_get "/api/v1/events/latest?type=tasks.calendar_sync_enabled")

    if validate_event "tasks.calendar_sync_enabled" "userId calendarId syncScope" "$event"; then
        log_pass "tasks.calendar_sync_enabled: Event emitted with correct payload"
    else
        log_fail "tasks.calendar_sync_enabled: Event missing or malformed"
    fi
}

# ==============================================================================
# Event: tasks.calendar_sync_disabled
# ==============================================================================
test_event_calendar_sync_disabled() {
    log_info "Testing tasks.calendar_sync_disabled event..."

    local response
    response=$(http_post "/api/v1/tasks/settings/calendar-sync" "{
        \"enabled\": false,
        \"reason\": \"test-disable\"
    }")

    sleep 1

    local event
    event=$(http_get "/api/v1/events/latest?type=tasks.calendar_sync_disabled")

    if validate_event "tasks.calendar_sync_disabled" "userId calendarId reason" "$event"; then
        log_pass "tasks.calendar_sync_disabled: Event emitted with correct payload"
    else
        log_fail "tasks.calendar_sync_disabled: Event missing or malformed"
    fi
}

# ==============================================================================
# Event: tasks.task_synced_to_calendar
# ==============================================================================
test_event_task_synced_to_calendar() {
    log_info "Testing tasks.task_synced_to_calendar event..."

    # First enable sync
    http_post "/api/v1/tasks/settings/calendar-sync" "{
        \"enabled\": true,
        \"calendarId\": \"primary\",
        \"syncScope\": \"all-with-due-dates\"
    }" > /dev/null

    # Trigger sync for a specific task
    if [[ -n "${TEST_TASK_ID:-}" ]]; then
        local response
        response=$(http_post "/api/v1/tasks/${TEST_TASK_ID}/sync-to-calendar" "{}")

        sleep 1

        local event
        event=$(http_get "/api/v1/events/latest?type=tasks.task_synced_to_calendar&taskId=${TEST_TASK_ID}")

        if validate_event "tasks.task_synced_to_calendar" "taskId calendarEventId syncedAt" "$event"; then
            log_pass "tasks.task_synced_to_calendar: Event emitted with correct payload"
        else
            log_fail "tasks.task_synced_to_calendar: Event missing or malformed"
        fi
    else
        log_fail "tasks.task_synced_to_calendar: No test task available"
    fi
}

# ==============================================================================
# Event: tasks.task_completed
# ==============================================================================
test_event_task_completed() {
    log_info "Testing tasks.task_completed event..."

    if [[ -z "${TEST_TASK_ID:-}" ]]; then
        log_fail "tasks.task_completed: No test task available"
        return
    fi

    local response
    response=$(http_patch "/api/v1/tasks/${TEST_TASK_ID}" "{
        \"completed\": true,
        \"completedAt\": \"$(date -u +%Y-%m-%dT%H:%M:%SZ)\"
    }")

    sleep 1

    local event
    event=$(http_get "/api/v1/events/latest?type=tasks.task_completed&taskId=${TEST_TASK_ID}")

    if validate_event "tasks.task_completed" "taskId completedAt" "$event"; then
        log_pass "tasks.task_completed: Event emitted with correct payload"
    else
        log_fail "tasks.task_completed: Event missing or malformed"
    fi
}

# ==============================================================================
# Event: tasks.task_deleted
# ==============================================================================
test_event_task_deleted() {
    log_info "Testing tasks.task_deleted event..."

    if [[ -z "${TEST_TASK_ID:-}" ]]; then
        log_fail "tasks.task_deleted: No test task available"
        return
    fi

    local response
    response=$(http_delete "/api/v1/tasks/${TEST_TASK_ID}")

    sleep 1

    local event
    event=$(http_get "/api/v1/events/latest?type=tasks.task_deleted&taskId=${TEST_TASK_ID}")

    if validate_event "tasks.task_deleted" "taskId deletedAt" "$event"; then
        log_pass "tasks.task_deleted: Event emitted with correct payload"
    else
        log_fail "tasks.task_deleted: Event missing or malformed"
    fi

    unset TEST_TASK_ID
}

# ==============================================================================
# Cleanup
# ==============================================================================
cleanup_test_data() {
    log_info "Cleaning up test data..."

    # Delete test list if it exists
    if [[ -n "${TEST_LIST_ID:-}" ]]; then
        http_delete "/api/v1/tasks/lists/${TEST_LIST_ID}" || true
    fi

    log_info "Cleanup complete"
}

# ==============================================================================
# Main Execution
# ==============================================================================
main() {
    echo "========================================"
    echo "  Tasks App Event Tests"
    echo "========================================"
    echo ""

    # Test all event types
    test_event_session_started
    test_event_list_created
    test_event_task_created
    test_event_task_updated
    test_event_subtask_created
    test_event_subtask_completed
    test_event_attachment_uploaded
    test_event_ai_priority_generated
    test_event_calendar_sync_enabled
    test_event_calendar_sync_disabled
    test_event_task_synced_to_calendar
    test_event_task_completed
    test_event_task_deleted

    # Cleanup
    cleanup_test_data

    # Summary
    echo ""
    echo "========================================"
    echo "  Test Summary"
    echo "========================================"
    echo -e "  ${GREEN}Passed:${NC} $PASSED"
    echo -e "  ${RED}Failed:${NC} $FAILED"
    echo "========================================"

    if [[ $FAILED -gt 0 ]]; then
        exit 1
    fi
}

# Run if executed directly
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi
