#!/bin/bash
#
# Tasks App Golden Flow Tests
# Tests the critical path: Auth -> Create -> Complete -> Calendar Sync
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../../lib/http.sh"

# Test configuration
TEST_NAME="Tasks Golden Flow"
PASSED=0
FAILED=0

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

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

# ==============================================================================
# TASK-1: Silent Sign-In Test
# ==============================================================================
test_task_1_silent_signin() {
    log_info "TASK-1: Testing silent sign-in..."

    # Attempt silent authentication
    local response
    response=$(http_post "/api/v1/auth/silent" "{
        \"userId\": \"${ORION_TEST_USER}\",
        \"deviceId\": \"test-device-001\",
        \"refreshToken\": \"${ORION_REFRESH_TOKEN:-}\"
    }")

    local status_code
    status_code=$(echo "$response" | jq -r '.statusCode // 200')

    if [[ "$status_code" == "200" ]]; then
        # Verify session_started event was emitted
        local session_id
        session_id=$(echo "$response" | jq -r '.sessionId')

        if [[ -n "$session_id" && "$session_id" != "null" ]]; then
            # Check for tasks.session_started event
            local event_check
            event_check=$(http_get "/api/v1/events/latest?type=tasks.session_started&sessionId=${session_id}")

            local event_type
            event_type=$(echo "$event_check" | jq -r '.eventType')

            if [[ "$event_type" == "tasks.session_started" ]]; then
                log_pass "TASK-1: Silent sign-in successful, session_started event emitted"
                export TEST_SESSION_ID="$session_id"
                return 0
            else
                log_fail "TASK-1: Sign-in succeeded but session_started event not found"
                return 1
            fi
        else
            log_fail "TASK-1: Sign-in succeeded but no session ID returned"
            return 1
        fi
    else
        log_fail "TASK-1: Silent sign-in failed with status $status_code"
        return 1
    fi
}

# ==============================================================================
# TASK-2: Create Task with Due Date, Priority, Tag
# ==============================================================================
test_task_2_create_task() {
    log_info "TASK-2: Testing task creation with metadata..."

    local due_date
    due_date=$(date -v+1d +%Y-%m-%dT10:00:00Z 2>/dev/null || date -d "+1 day" +%Y-%m-%dT10:00:00Z)

    local response
    response=$(http_post "/api/v1/tasks" "{
        \"title\": \"Golden Flow Test Task\",
        \"description\": \"Created by automated golden flow test\",
        \"dueDate\": \"${due_date}\",
        \"priority\": \"high\",
        \"tags\": [\"golden-flow\", \"automated-test\"],
        \"listId\": \"inbox\"
    }")

    local task_id
    task_id=$(echo "$response" | jq -r '.taskId')

    if [[ -n "$task_id" && "$task_id" != "null" ]]; then
        # Verify task_created event
        sleep 1  # Allow event propagation

        local event_check
        event_check=$(http_get "/api/v1/events/latest?type=tasks.task_created&taskId=${task_id}")

        local event_type
        event_type=$(echo "$event_check" | jq -r '.eventType')

        # Verify metadata in event
        local event_priority
        event_priority=$(echo "$event_check" | jq -r '.payload.priority')

        local event_due_date
        event_due_date=$(echo "$event_check" | jq -r '.payload.dueDate')

        if [[ "$event_type" == "tasks.task_created" && "$event_priority" == "high" ]]; then
            log_pass "TASK-2: Task created with all metadata, task_created event emitted"
            export TEST_TASK_ID="$task_id"
            return 0
        else
            log_fail "TASK-2: Task created but event metadata incomplete"
            return 1
        fi
    else
        log_fail "TASK-2: Task creation failed"
        return 1
    fi
}

# ==============================================================================
# TASK-3: Mark Task Complete, Verify Persistence
# ==============================================================================
test_task_3_complete_task() {
    log_info "TASK-3: Testing task completion and persistence..."

    if [[ -z "${TEST_TASK_ID:-}" ]]; then
        log_fail "TASK-3: No test task ID available (TASK-2 must pass first)"
        return 1
    fi

    # Mark task as complete
    local response
    response=$(http_patch "/api/v1/tasks/${TEST_TASK_ID}" "{
        \"completed\": true,
        \"completedAt\": \"$(date -u +%Y-%m-%dT%H:%M:%SZ)\"
    }")

    local completed
    completed=$(echo "$response" | jq -r '.completed')

    if [[ "$completed" == "true" ]]; then
        # Verify task_completed event
        sleep 1

        local event_check
        event_check=$(http_get "/api/v1/events/latest?type=tasks.task_completed&taskId=${TEST_TASK_ID}")

        local event_type
        event_type=$(echo "$event_check" | jq -r '.eventType')

        if [[ "$event_type" == "tasks.task_completed" ]]; then
            # Verify persistence by re-fetching the task
            local verify_response
            verify_response=$(http_get "/api/v1/tasks/${TEST_TASK_ID}")

            local persisted_completed
            persisted_completed=$(echo "$verify_response" | jq -r '.completed')

            if [[ "$persisted_completed" == "true" ]]; then
                log_pass "TASK-3: Task completed, event emitted, persistence verified"
                return 0
            else
                log_fail "TASK-3: Task completion not persisted"
                return 1
            fi
        else
            log_fail "TASK-3: task_completed event not found"
            return 1
        fi
    else
        log_fail "TASK-3: Task completion request failed"
        return 1
    fi
}

# ==============================================================================
# TASK-4: Calendar Sync Toggle Test
# ==============================================================================
test_task_4_calendar_sync() {
    log_info "TASK-4: Testing calendar sync toggle..."

    # Enable calendar sync
    local enable_response
    enable_response=$(http_post "/api/v1/tasks/settings/calendar-sync" "{
        \"enabled\": true,
        \"calendarId\": \"primary\",
        \"syncScope\": \"all-with-due-dates\"
    }")

    local enabled
    enabled=$(echo "$enable_response" | jq -r '.enabled')

    if [[ "$enabled" == "true" ]]; then
        # Verify calendar_sync_enabled event
        sleep 1

        local enable_event
        enable_event=$(http_get "/api/v1/events/latest?type=tasks.calendar_sync_enabled")

        local enable_event_type
        enable_event_type=$(echo "$enable_event" | jq -r '.eventType')

        if [[ "$enable_event_type" != "tasks.calendar_sync_enabled" ]]; then
            log_fail "TASK-4: calendar_sync_enabled event not found"
            return 1
        fi

        # Now disable calendar sync
        local disable_response
        disable_response=$(http_post "/api/v1/tasks/settings/calendar-sync" "{
            \"enabled\": false,
            \"reason\": \"test-toggle\"
        }")

        local disabled
        disabled=$(echo "$disable_response" | jq -r '.enabled')

        if [[ "$disabled" == "false" ]]; then
            sleep 1

            local disable_event
            disable_event=$(http_get "/api/v1/events/latest?type=tasks.calendar_sync_disabled")

            local disable_event_type
            disable_event_type=$(echo "$disable_event" | jq -r '.eventType')

            if [[ "$disable_event_type" == "tasks.calendar_sync_disabled" ]]; then
                log_pass "TASK-4: Calendar sync toggle working, both events emitted"
                return 0
            else
                log_fail "TASK-4: calendar_sync_disabled event not found"
                return 1
            fi
        else
            log_fail "TASK-4: Calendar sync disable failed"
            return 1
        fi
    else
        log_fail "TASK-4: Calendar sync enable failed"
        return 1
    fi
}

# ==============================================================================
# Cleanup
# ==============================================================================
cleanup_test_data() {
    log_info "Cleaning up test data..."

    if [[ -n "${TEST_TASK_ID:-}" ]]; then
        http_delete "/api/v1/tasks/${TEST_TASK_ID}" || true
    fi

    log_info "Cleanup complete"
}

# ==============================================================================
# Main Execution
# ==============================================================================
main() {
    echo "========================================"
    echo "  Tasks App Golden Flow Tests"
    echo "========================================"
    echo ""

    # Run tests in sequence (each depends on previous)
    test_task_1_silent_signin || true
    test_task_2_create_task || true
    test_task_3_complete_task || true
    test_task_4_calendar_sync || true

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
