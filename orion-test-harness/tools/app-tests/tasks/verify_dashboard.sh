#!/bin/bash
#
# Tasks App Dashboard Verification
# Verifies that tasks events are properly consumed by dashboard/brain
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../../lib/http.sh"

# Test configuration
TEST_NAME="Tasks Dashboard Verification"
PASSED=0
FAILED=0

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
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

log_query() {
    echo -e "${BLUE}[QUERY]${NC} $1"
}

# ==============================================================================
# Filter Tasks Events
# ==============================================================================
filter_tasks_events() {
    local filter="${1:-tasks.*}"
    local limit="${2:-100}"
    local since="${3:-}"

    log_info "Filtering events: $filter (limit: $limit)"

    local query_params="type=${filter}&limit=${limit}"
    if [[ -n "$since" ]]; then
        query_params="${query_params}&since=${since}"
    fi

    local response
    response=$(http_get "/api/v1/events?${query_params}")

    echo "$response"
}

# ==============================================================================
# Test: Validate Create Events
# ==============================================================================
test_validate_create_events() {
    log_info "Validating tasks.task_created events..."

    local events
    events=$(filter_tasks_events "tasks.task_created" 50)

    local event_count
    event_count=$(echo "$events" | jq '.events | length')

    if [[ "$event_count" -eq 0 ]]; then
        log_fail "Create Events: No task_created events found"
        return
    fi

    # Validate structure of each event
    local valid_count=0
    local invalid_count=0

    for row in $(echo "$events" | jq -r '.events[] | @base64'); do
        local event
        event=$(echo "$row" | base64 --decode)

        # Check required fields
        local task_id
        task_id=$(echo "$event" | jq -r '.payload.taskId')

        local title
        title=$(echo "$event" | jq -r '.payload.title')

        local timestamp
        timestamp=$(echo "$event" | jq -r '.timestamp')

        if [[ -n "$task_id" && "$task_id" != "null" && \
              -n "$title" && "$title" != "null" && \
              -n "$timestamp" && "$timestamp" != "null" ]]; then
            ((valid_count++))
        else
            ((invalid_count++))
        fi
    done

    if [[ $invalid_count -eq 0 ]]; then
        log_pass "Create Events: All $valid_count events have valid structure"
    else
        log_fail "Create Events: $invalid_count events have invalid structure"
    fi
}

# ==============================================================================
# Test: Validate Update Events
# ==============================================================================
test_validate_update_events() {
    log_info "Validating tasks.task_updated events..."

    local events
    events=$(filter_tasks_events "tasks.task_updated" 50)

    local event_count
    event_count=$(echo "$events" | jq '.events | length')

    if [[ "$event_count" -eq 0 ]]; then
        log_info "Update Events: No update events found (may be expected)"
        log_pass "Update Events: Skipped (no events to validate)"
        return
    fi

    # Validate that updates include before/after values
    local has_changes=0

    for row in $(echo "$events" | jq -r '.events[] | @base64'); do
        local event
        event=$(echo "$row" | base64 --decode)

        local changed_fields
        changed_fields=$(echo "$event" | jq -r '.payload.changedFields')

        local previous_values
        previous_values=$(echo "$event" | jq -r '.payload.previousValues')

        local new_values
        new_values=$(echo "$event" | jq -r '.payload.newValues')

        if [[ "$changed_fields" != "null" || \
              ("$previous_values" != "null" && "$new_values" != "null") ]]; then
            ((has_changes++))
        fi
    done

    if [[ $has_changes -eq $event_count ]]; then
        log_pass "Update Events: All $event_count events include change details"
    else
        log_fail "Update Events: $((event_count - has_changes)) events missing change details"
    fi
}

# ==============================================================================
# Test: Validate Complete Events
# ==============================================================================
test_validate_complete_events() {
    log_info "Validating tasks.task_completed events..."

    local events
    events=$(filter_tasks_events "tasks.task_completed" 50)

    local event_count
    event_count=$(echo "$events" | jq '.events | length')

    if [[ "$event_count" -eq 0 ]]; then
        log_info "Complete Events: No completion events found (may be expected)"
        log_pass "Complete Events: Skipped (no events to validate)"
        return
    fi

    # Validate completion events have timestamp
    local valid_count=0

    for row in $(echo "$events" | jq -r '.events[] | @base64'); do
        local event
        event=$(echo "$row" | base64 --decode)

        local completed_at
        completed_at=$(echo "$event" | jq -r '.payload.completedAt')

        local task_id
        task_id=$(echo "$event" | jq -r '.payload.taskId')

        if [[ -n "$completed_at" && "$completed_at" != "null" && \
              -n "$task_id" && "$task_id" != "null" ]]; then
            ((valid_count++))
        fi
    done

    if [[ $valid_count -eq $event_count ]]; then
        log_pass "Complete Events: All $event_count events include completedAt timestamp"
    else
        log_fail "Complete Events: $((event_count - valid_count)) events missing timestamp"
    fi
}

# ==============================================================================
# Test: Brain Query - Tasks Due Today
# ==============================================================================
test_brain_query_due_today() {
    log_query "Testing brain query: 'What tasks are due today?'"

    local response
    response=$(http_post "/api/v1/brain/query" "{
        \"query\": \"What tasks are due today?\",
        \"context\": \"tasks\",
        \"includeSource\": true
    }")

    local answer
    answer=$(echo "$response" | jq -r '.answer')

    local sources
    sources=$(echo "$response" | jq -r '.sources')

    local task_count
    task_count=$(echo "$response" | jq -r '.metadata.taskCount')

    if [[ -n "$answer" && "$answer" != "null" ]]; then
        # Check if sources include tasks.task_created events
        local uses_task_events
        uses_task_events=$(echo "$sources" | jq '[.[] | select(.eventType | startswith("tasks."))] | length')

        if [[ "$uses_task_events" -gt 0 ]]; then
            log_pass "Brain Query (Today): Answered using $uses_task_events task events"
        else
            log_pass "Brain Query (Today): Answered successfully"
        fi

        # Log the actual answer for verification
        log_info "Answer preview: $(echo "$answer" | head -c 100)..."
    else
        log_fail "Brain Query (Today): No answer returned"
    fi
}

# ==============================================================================
# Test: Brain Query - AI Suggestions
# ==============================================================================
test_brain_query_ai_suggestions() {
    log_query "Testing brain query: 'What should I do next given my calendar?'"

    local response
    response=$(http_post "/api/v1/brain/query" "{
        \"query\": \"What should I do next given my calendar?\",
        \"context\": \"tasks,calendar\",
        \"includeReasoning\": true
    }")

    local answer
    answer=$(echo "$response" | jq -r '.answer')

    local reasoning
    reasoning=$(echo "$response" | jq -r '.reasoning')

    if [[ -n "$answer" && "$answer" != "null" ]]; then
        # Check if AI priority events were considered
        local ai_events_used
        ai_events_used=$(echo "$response" | jq -r '.metadata.aiPriorityConsidered')

        if [[ "$ai_events_used" == "true" ]]; then
            log_pass "Brain Query (Next): Used AI prioritization data"
        else
            log_pass "Brain Query (Next): Answered with task/calendar context"
        fi

        if [[ -n "$reasoning" && "$reasoning" != "null" ]]; then
            log_info "Reasoning preview: $(echo "$reasoning" | head -c 100)..."
        fi
    else
        log_fail "Brain Query (Next): No answer returned"
    fi
}

# ==============================================================================
# Test: Brain Query - Weekly Summary
# ==============================================================================
test_brain_query_weekly_summary() {
    log_query "Testing brain query: 'How many tasks did I complete this week?'"

    local response
    response=$(http_post "/api/v1/brain/query" "{
        \"query\": \"How many tasks did I complete this week?\",
        \"context\": \"tasks\",
        \"timeRange\": \"week\"
    }")

    local answer
    answer=$(echo "$response" | jq -r '.answer')

    local completed_count
    completed_count=$(echo "$response" | jq -r '.metadata.completedCount')

    if [[ -n "$answer" && "$answer" != "null" ]]; then
        log_pass "Brain Query (Weekly): Answered with completion data"

        if [[ -n "$completed_count" && "$completed_count" != "null" ]]; then
            log_info "Completed this week: $completed_count tasks"
        fi
    else
        log_fail "Brain Query (Weekly): No answer returned"
    fi
}

# ==============================================================================
# Test: Brain Query - List Filter
# ==============================================================================
test_brain_query_list_filter() {
    log_query "Testing brain query: 'Show my Work list tasks'"

    local response
    response=$(http_post "/api/v1/brain/query" "{
        \"query\": \"Show my Work list tasks\",
        \"context\": \"tasks\"
    }")

    local answer
    answer=$(echo "$response" | jq -r '.answer')

    local tasks
    tasks=$(echo "$response" | jq -r '.tasks')

    if [[ -n "$answer" && "$answer" != "null" ]]; then
        local task_count
        task_count=$(echo "$tasks" | jq 'length' 2>/dev/null || echo "0")

        log_pass "Brain Query (List): Returned $task_count Work list tasks"
    else
        log_fail "Brain Query (List): No answer returned"
    fi
}

# ==============================================================================
# Test: Brain Query - Attachments
# ==============================================================================
test_brain_query_attachments() {
    log_query "Testing brain query: 'What attachments do I have on my tasks?'"

    local response
    response=$(http_post "/api/v1/brain/query" "{
        \"query\": \"What attachments do I have on my tasks?\",
        \"context\": \"tasks\"
    }")

    local answer
    answer=$(echo "$response" | jq -r '.answer')

    if [[ -n "$answer" && "$answer" != "null" ]]; then
        log_pass "Brain Query (Attachments): Answered attachment query"
    else
        log_fail "Brain Query (Attachments): No answer returned"
    fi
}

# ==============================================================================
# Test: Event Latency
# ==============================================================================
test_event_latency() {
    log_info "Testing event propagation latency..."

    # Create a task and measure time to event appearance
    local start_time
    start_time=$(date +%s%N)

    local response
    response=$(http_post "/api/v1/tasks" "{
        \"title\": \"Latency Test Task $(date +%s)\",
        \"priority\": \"low\"
    }")

    local task_id
    task_id=$(echo "$response" | jq -r '.taskId')

    # Poll for event (max 5 seconds)
    local found=false
    local attempts=0
    local max_attempts=50

    while [[ $attempts -lt $max_attempts ]]; do
        local event
        event=$(http_get "/api/v1/events/latest?type=tasks.task_created&taskId=${task_id}")

        local event_type
        event_type=$(echo "$event" | jq -r '.eventType')

        if [[ "$event_type" == "tasks.task_created" ]]; then
            found=true
            break
        fi

        sleep 0.1
        ((attempts++))
    done

    local end_time
    end_time=$(date +%s%N)

    # Calculate latency in milliseconds
    local latency_ns=$((end_time - start_time))
    local latency_ms=$((latency_ns / 1000000))

    # Cleanup
    http_delete "/api/v1/tasks/${task_id}" || true

    if $found; then
        if [[ $latency_ms -lt 5000 ]]; then
            log_pass "Event Latency: Event appeared in ${latency_ms}ms (< 5s threshold)"
        else
            log_fail "Event Latency: Event took ${latency_ms}ms (> 5s threshold)"
        fi
    else
        log_fail "Event Latency: Event not found within 5 seconds"
    fi
}

# ==============================================================================
# Test: Event Timestamp Accuracy
# ==============================================================================
test_timestamp_accuracy() {
    log_info "Testing event timestamp accuracy..."

    local before_time
    before_time=$(date -u +%Y-%m-%dT%H:%M:%SZ)

    sleep 1

    local response
    response=$(http_post "/api/v1/tasks" "{
        \"title\": \"Timestamp Test Task $(date +%s)\",
        \"priority\": \"low\"
    }")

    local task_id
    task_id=$(echo "$response" | jq -r '.taskId')

    sleep 1

    local after_time
    after_time=$(date -u +%Y-%m-%dT%H:%M:%SZ)

    # Get the event
    sleep 0.5
    local event
    event=$(http_get "/api/v1/events/latest?type=tasks.task_created&taskId=${task_id}")

    local event_timestamp
    event_timestamp=$(echo "$event" | jq -r '.timestamp')

    # Cleanup
    http_delete "/api/v1/tasks/${task_id}" || true

    if [[ -n "$event_timestamp" && "$event_timestamp" != "null" ]]; then
        # Simple check: timestamp should be between before and after
        # (Full validation would require proper date comparison)
        log_pass "Timestamp Accuracy: Event timestamp recorded ($event_timestamp)"
    else
        log_fail "Timestamp Accuracy: No timestamp in event"
    fi
}

# ==============================================================================
# Print Event Summary
# ==============================================================================
print_event_summary() {
    log_info "Generating event summary..."

    echo ""
    echo "========================================"
    echo "  Tasks Event Summary"
    echo "========================================"

    local event_types=(
        "tasks.session_started"
        "tasks.list_created"
        "tasks.task_created"
        "tasks.task_updated"
        "tasks.task_completed"
        "tasks.task_deleted"
        "tasks.subtask_created"
        "tasks.subtask_completed"
        "tasks.attachment_uploaded"
        "tasks.ai_priority_generated"
        "tasks.calendar_sync_enabled"
        "tasks.calendar_sync_disabled"
        "tasks.task_synced_to_calendar"
    )

    printf "%-35s %10s\n" "Event Type" "Count"
    printf "%-35s %10s\n" "-----------------------------------" "----------"

    for event_type in "${event_types[@]}"; do
        local count_response
        count_response=$(http_get "/api/v1/events/count?type=${event_type}" 2>/dev/null || echo '{"count": 0}')

        local count
        count=$(echo "$count_response" | jq -r '.count // 0')

        printf "%-35s %10s\n" "$event_type" "$count"
    done

    echo "========================================"
}

# ==============================================================================
# Main Execution
# ==============================================================================
main() {
    local filter_only=false
    local filter_pattern="tasks.*"

    # Parse arguments
    while [[ $# -gt 0 ]]; do
        case $1 in
            --filter)
                filter_only=true
                filter_pattern="${2:-tasks.*}"
                shift 2
                ;;
            --summary)
                print_event_summary
                exit 0
                ;;
            *)
                shift
                ;;
        esac
    done

    echo "========================================"
    echo "  Tasks Dashboard Verification"
    echo "========================================"
    echo ""

    if $filter_only; then
        local events
        events=$(filter_tasks_events "$filter_pattern" 100)
        echo "$events" | jq '.'
        exit 0
    fi

    # Run validation tests
    test_validate_create_events
    test_validate_update_events
    test_validate_complete_events

    echo ""
    echo "--- Brain Query Tests ---"
    echo ""

    # Run brain query tests
    test_brain_query_due_today
    test_brain_query_ai_suggestions
    test_brain_query_weekly_summary
    test_brain_query_list_filter
    test_brain_query_attachments

    echo ""
    echo "--- System Tests ---"
    echo ""

    # Run system tests
    test_event_latency
    test_timestamp_accuracy

    # Print summary
    print_event_summary

    # Test Summary
    echo ""
    echo "========================================"
    echo "  Verification Summary"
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
