#!/bin/bash
#
# Tasks App Lists and Smart Filters Tests
# Tests list creation, task assignment, and filter functionality
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../../lib/http.sh"

# Test configuration
TEST_NAME="Tasks Lists and Filters"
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

# Storage for test data
declare -a CREATED_LIST_IDS=()
declare -a CREATED_TASK_IDS=()

# ==============================================================================
# Test: Create Lists (Work, Personal, Custom)
# ==============================================================================
test_create_lists() {
    log_info "Testing list creation..."

    local lists=(
        '{"name": "Work", "color": "#0066CC", "icon": "briefcase"}'
        '{"name": "Personal", "color": "#33CC33", "icon": "person"}'
        '{"name": "Shopping", "color": "#FF9900", "icon": "cart"}'
        '{"name": "Health", "color": "#FF3366", "icon": "heart"}'
    )

    local all_passed=true

    for list_data in "${lists[@]}"; do
        local list_name
        list_name=$(echo "$list_data" | jq -r '.name')

        local response
        response=$(http_post "/api/v1/tasks/lists" "$list_data")

        local list_id
        list_id=$(echo "$response" | jq -r '.listId')

        if [[ -n "$list_id" && "$list_id" != "null" ]]; then
            CREATED_LIST_IDS+=("$list_id")

            # Verify list_created event
            sleep 0.5
            local event
            event=$(http_get "/api/v1/events/latest?type=tasks.list_created&listId=${list_id}")

            local event_type
            event_type=$(echo "$event" | jq -r '.eventType')

            if [[ "$event_type" != "tasks.list_created" ]]; then
                log_fail "List '$list_name': Created but event not emitted"
                all_passed=false
            fi
        else
            log_fail "List '$list_name': Creation failed"
            all_passed=false
        fi
    done

    if $all_passed; then
        log_pass "Create Lists: All ${#lists[@]} lists created with events"
    fi
}

# ==============================================================================
# Test: Create Tasks in Lists
# ==============================================================================
test_create_tasks_in_lists() {
    log_info "Testing task creation in lists..."

    if [[ ${#CREATED_LIST_IDS[@]} -lt 2 ]]; then
        log_fail "Create Tasks: Not enough lists available"
        return
    fi

    local work_list_id="${CREATED_LIST_IDS[0]}"
    local personal_list_id="${CREATED_LIST_IDS[1]}"

    # Get dates for different scenarios
    local today
    today=$(date -u +%Y-%m-%dT10:00:00Z)

    local tomorrow
    tomorrow=$(date -v+1d -u +%Y-%m-%dT10:00:00Z 2>/dev/null || date -d "+1 day" -u +%Y-%m-%dT10:00:00Z)

    local next_week
    next_week=$(date -v+7d -u +%Y-%m-%dT10:00:00Z 2>/dev/null || date -d "+7 days" -u +%Y-%m-%dT10:00:00Z)

    # Create tasks with various properties
    local tasks=(
        "{\"title\": \"Work Task Today\", \"listId\": \"${work_list_id}\", \"dueDate\": \"${today}\", \"priority\": \"high\", \"flagged\": true}"
        "{\"title\": \"Work Task Tomorrow\", \"listId\": \"${work_list_id}\", \"dueDate\": \"${tomorrow}\", \"priority\": \"medium\", \"flagged\": false}"
        "{\"title\": \"Personal Task Today\", \"listId\": \"${personal_list_id}\", \"dueDate\": \"${today}\", \"priority\": \"low\", \"flagged\": true}"
        "{\"title\": \"Personal Task Next Week\", \"listId\": \"${personal_list_id}\", \"dueDate\": \"${next_week}\", \"priority\": \"medium\", \"flagged\": false}"
        "{\"title\": \"Work Task No Date\", \"listId\": \"${work_list_id}\", \"priority\": \"high\", \"flagged\": true}"
    )

    local all_passed=true

    for task_data in "${tasks[@]}"; do
        local task_title
        task_title=$(echo "$task_data" | jq -r '.title')

        local response
        response=$(http_post "/api/v1/tasks" "$task_data")

        local task_id
        task_id=$(echo "$response" | jq -r '.taskId')

        if [[ -n "$task_id" && "$task_id" != "null" ]]; then
            CREATED_TASK_IDS+=("$task_id")
        else
            log_fail "Task '$task_title': Creation failed"
            all_passed=false
        fi
    done

    if $all_passed; then
        log_pass "Create Tasks: All ${#tasks[@]} tasks created in lists"
    fi
}

# ==============================================================================
# Test: Today Filter
# ==============================================================================
test_filter_today() {
    log_info "Testing Today filter..."

    local response
    response=$(http_get "/api/v1/tasks?filter=today")

    local count
    count=$(echo "$response" | jq '.tasks | length')

    # We created 2 tasks due today
    if [[ "$count" -ge 2 ]]; then
        # Verify all returned tasks are actually due today
        local today_date
        today_date=$(date -u +%Y-%m-%d)

        local all_today=true
        for row in $(echo "$response" | jq -r '.tasks[] | @base64'); do
            local task
            task=$(echo "$row" | base64 --decode)

            local due_date
            due_date=$(echo "$task" | jq -r '.dueDate' | cut -d'T' -f1)

            if [[ "$due_date" != "$today_date" ]]; then
                all_today=false
                break
            fi
        done

        if $all_today; then
            log_pass "Today Filter: Returns $count tasks, all due today"
        else
            log_fail "Today Filter: Contains tasks not due today"
        fi
    else
        log_fail "Today Filter: Expected at least 2 tasks, got $count"
    fi
}

# ==============================================================================
# Test: Scheduled Filter
# ==============================================================================
test_filter_scheduled() {
    log_info "Testing Scheduled filter..."

    local response
    response=$(http_get "/api/v1/tasks?filter=scheduled")

    local count
    count=$(echo "$response" | jq '.tasks | length')

    # We created 4 tasks with due dates
    if [[ "$count" -ge 4 ]]; then
        # Verify all returned tasks have due dates
        local all_scheduled=true
        for row in $(echo "$response" | jq -r '.tasks[] | @base64'); do
            local task
            task=$(echo "$row" | base64 --decode)

            local due_date
            due_date=$(echo "$task" | jq -r '.dueDate')

            if [[ -z "$due_date" || "$due_date" == "null" ]]; then
                all_scheduled=false
                break
            fi
        done

        if $all_scheduled; then
            log_pass "Scheduled Filter: Returns $count tasks, all have due dates"
        else
            log_fail "Scheduled Filter: Contains tasks without due dates"
        fi
    else
        log_fail "Scheduled Filter: Expected at least 4 tasks, got $count"
    fi
}

# ==============================================================================
# Test: Flagged Filter
# ==============================================================================
test_filter_flagged() {
    log_info "Testing Flagged filter..."

    local response
    response=$(http_get "/api/v1/tasks?filter=flagged")

    local count
    count=$(echo "$response" | jq '.tasks | length')

    # We created 3 flagged tasks
    if [[ "$count" -ge 3 ]]; then
        # Verify all returned tasks are flagged
        local all_flagged=true
        for row in $(echo "$response" | jq -r '.tasks[] | @base64'); do
            local task
            task=$(echo "$row" | base64 --decode)

            local flagged
            flagged=$(echo "$task" | jq -r '.flagged')

            if [[ "$flagged" != "true" ]]; then
                all_flagged=false
                break
            fi
        done

        if $all_flagged; then
            log_pass "Flagged Filter: Returns $count tasks, all are flagged"
        else
            log_fail "Flagged Filter: Contains unflagged tasks"
        fi
    else
        log_fail "Flagged Filter: Expected at least 3 tasks, got $count"
    fi
}

# ==============================================================================
# Test: Verify Counts Match
# ==============================================================================
test_verify_counts() {
    log_info "Testing filter count accuracy..."

    # Get counts from API
    local counts_response
    counts_response=$(http_get "/api/v1/tasks/counts")

    local today_count
    today_count=$(echo "$counts_response" | jq -r '.today')

    local scheduled_count
    scheduled_count=$(echo "$counts_response" | jq -r '.scheduled')

    local flagged_count
    flagged_count=$(echo "$counts_response" | jq -r '.flagged')

    # Get actual filtered results
    local today_actual
    today_actual=$(http_get "/api/v1/tasks?filter=today" | jq '.tasks | length')

    local scheduled_actual
    scheduled_actual=$(http_get "/api/v1/tasks?filter=scheduled" | jq '.tasks | length')

    local flagged_actual
    flagged_actual=$(http_get "/api/v1/tasks?filter=flagged" | jq '.tasks | length')

    local all_match=true

    if [[ "$today_count" != "$today_actual" ]]; then
        log_fail "Count Mismatch: Today count ($today_count) != actual ($today_actual)"
        all_match=false
    fi

    if [[ "$scheduled_count" != "$scheduled_actual" ]]; then
        log_fail "Count Mismatch: Scheduled count ($scheduled_count) != actual ($scheduled_actual)"
        all_match=false
    fi

    if [[ "$flagged_count" != "$flagged_actual" ]]; then
        log_fail "Count Mismatch: Flagged count ($flagged_count) != actual ($flagged_actual)"
        all_match=false
    fi

    if $all_match; then
        log_pass "Verify Counts: All filter counts match actual results"
    fi
}

# ==============================================================================
# Test: Metadata Persistence
# ==============================================================================
test_metadata_persistence() {
    log_info "Testing list metadata persistence..."

    if [[ ${#CREATED_LIST_IDS[@]} -eq 0 ]]; then
        log_fail "Metadata Persistence: No lists to test"
        return
    fi

    local list_id="${CREATED_LIST_IDS[0]}"

    # Get original list data
    local original
    original=$(http_get "/api/v1/tasks/lists/${list_id}")

    local original_name
    original_name=$(echo "$original" | jq -r '.name')

    local original_color
    original_color=$(echo "$original" | jq -r '.color')

    local original_icon
    original_icon=$(echo "$original" | jq -r '.icon')

    # Simulate persistence check by requesting again
    # In a real test, this might involve restarting the service
    sleep 1

    local retrieved
    retrieved=$(http_get "/api/v1/tasks/lists/${list_id}")

    local retrieved_name
    retrieved_name=$(echo "$retrieved" | jq -r '.name')

    local retrieved_color
    retrieved_color=$(echo "$retrieved" | jq -r '.color')

    local retrieved_icon
    retrieved_icon=$(echo "$retrieved" | jq -r '.icon')

    if [[ "$original_name" == "$retrieved_name" && \
          "$original_color" == "$retrieved_color" && \
          "$original_icon" == "$retrieved_icon" ]]; then
        log_pass "Metadata Persistence: List metadata persisted correctly"
    else
        log_fail "Metadata Persistence: List metadata changed after retrieval"
    fi
}

# ==============================================================================
# Test: List-specific Task Filtering
# ==============================================================================
test_list_specific_filter() {
    log_info "Testing list-specific task filtering..."

    if [[ ${#CREATED_LIST_IDS[@]} -lt 2 ]]; then
        log_fail "List Filter: Not enough lists available"
        return
    fi

    local work_list_id="${CREATED_LIST_IDS[0]}"

    local response
    response=$(http_get "/api/v1/tasks?listId=${work_list_id}")

    local count
    count=$(echo "$response" | jq '.tasks | length')

    # We created 3 work tasks
    if [[ "$count" -ge 3 ]]; then
        # Verify all returned tasks belong to the work list
        local all_correct_list=true
        for row in $(echo "$response" | jq -r '.tasks[] | @base64'); do
            local task
            task=$(echo "$row" | base64 --decode)

            local task_list_id
            task_list_id=$(echo "$task" | jq -r '.listId')

            if [[ "$task_list_id" != "$work_list_id" ]]; then
                all_correct_list=false
                break
            fi
        done

        if $all_correct_list; then
            log_pass "List Filter: Returns $count tasks, all belong to Work list"
        else
            log_fail "List Filter: Contains tasks from other lists"
        fi
    else
        log_fail "List Filter: Expected at least 3 tasks, got $count"
    fi
}

# ==============================================================================
# Cleanup
# ==============================================================================
cleanup_test_data() {
    log_info "Cleaning up test data..."

    # Delete test tasks
    for task_id in "${CREATED_TASK_IDS[@]}"; do
        http_delete "/api/v1/tasks/${task_id}" || true
    done

    # Delete test lists
    for list_id in "${CREATED_LIST_IDS[@]}"; do
        http_delete "/api/v1/tasks/lists/${list_id}" || true
    done

    log_info "Cleanup complete"
}

# ==============================================================================
# Main Execution
# ==============================================================================
main() {
    echo "========================================"
    echo "  Tasks Lists and Smart Filters Tests"
    echo "========================================"
    echo ""

    # Run tests
    test_create_lists
    test_create_tasks_in_lists
    test_filter_today
    test_filter_scheduled
    test_filter_flagged
    test_verify_counts
    test_metadata_persistence
    test_list_specific_filter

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
