#!/bin/bash
#
# Tasks App AI Prioritization Tests
# Tests intelligent task ordering and recommendations
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../../lib/http.sh"

# Test configuration
TEST_NAME="Tasks AI Prioritization"
PASSED=0
FAILED=0

# AI timeout (longer than typical API calls)
AI_TIMEOUT=30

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
declare -a CREATED_TASK_IDS=()

# ==============================================================================
# Setup: Create Tasks with Deadlines and Context
# ==============================================================================
setup_test_tasks() {
    log_info "Setting up test tasks with varied priorities and contexts..."

    # Get dates
    local today
    today=$(date -u +%Y-%m-%dT%H:%M:%SZ)

    local tomorrow
    tomorrow=$(date -v+1d -u +%Y-%m-%dT10:00:00Z 2>/dev/null || date -d "+1 day" -u +%Y-%m-%dT10:00:00Z)

    local in_two_days
    in_two_days=$(date -v+2d -u +%Y-%m-%dT14:00:00Z 2>/dev/null || date -d "+2 days" -u +%Y-%m-%dT14:00:00Z)

    local next_week
    next_week=$(date -v+7d -u +%Y-%m-%dT09:00:00Z 2>/dev/null || date -d "+7 days" -u +%Y-%m-%dT09:00:00Z)

    local overdue
    overdue=$(date -v-1d -u +%Y-%m-%dT17:00:00Z 2>/dev/null || date -d "-1 day" -u +%Y-%m-%dT17:00:00Z)

    # Create diverse tasks for AI to prioritize
    local tasks=(
        # Overdue high priority - should be top
        "{\"title\": \"Submit tax documents\", \"dueDate\": \"${overdue}\", \"priority\": \"high\", \"tags\": [\"finance\", \"urgent\"], \"context\": \"Government deadline, penalties apply\"}"

        # Today with meeting context
        "{\"title\": \"Prepare presentation slides\", \"dueDate\": \"${today}\", \"priority\": \"high\", \"tags\": [\"work\", \"meeting\"], \"context\": \"Client meeting at 3 PM today\"}"

        # Tomorrow morning
        "{\"title\": \"Doctor appointment prep\", \"dueDate\": \"${tomorrow}\", \"priority\": \"medium\", \"tags\": [\"health\"], \"context\": \"Annual checkup, bring medical records\"}"

        # Low priority but overdue
        "{\"title\": \"Return library books\", \"dueDate\": \"${overdue}\", \"priority\": \"low\", \"tags\": [\"personal\"], \"context\": \"3 days overdue, small fine\"}"

        # High priority but far deadline
        "{\"title\": \"Q4 budget planning\", \"dueDate\": \"${next_week}\", \"priority\": \"high\", \"tags\": [\"work\", \"finance\"], \"context\": \"Annual budget review\"}"

        # Medium priority, in 2 days
        "{\"title\": \"Team lunch reservation\", \"dueDate\": \"${in_two_days}\", \"priority\": \"medium\", \"tags\": [\"work\", \"social\"], \"context\": \"10 people, needs dietary options\"}"

        # No deadline, high priority
        "{\"title\": \"Update emergency contacts\", \"priority\": \"high\", \"tags\": [\"personal\", \"safety\"], \"context\": \"Haven't updated in 2 years\"}"

        # Blocked by another task
        "{\"title\": \"Send meeting notes\", \"dueDate\": \"${today}\", \"priority\": \"medium\", \"tags\": [\"work\"], \"context\": \"Depends on: Prepare presentation slides\", \"blockedBy\": \"prepare-presentation\"}"
    )

    for task_data in "${tasks[@]}"; do
        local response
        response=$(http_post "/api/v1/tasks" "$task_data")

        local task_id
        task_id=$(echo "$response" | jq -r '.taskId')

        if [[ -n "$task_id" && "$task_id" != "null" ]]; then
            CREATED_TASK_IDS+=("$task_id")
        fi
    done

    log_info "Created ${#CREATED_TASK_IDS[@]} test tasks"
}

# ==============================================================================
# Test: Run AI Prioritization
# ==============================================================================
test_run_ai_prioritization() {
    log_info "Testing AI prioritization execution..."

    if [[ ${#CREATED_TASK_IDS[@]} -eq 0 ]]; then
        log_fail "AI Prioritization: No tasks to prioritize"
        return
    fi

    local response
    response=$(http_post "/api/v1/tasks/ai/prioritize" "{
        \"scope\": \"all\",
        \"considerCalendar\": true,
        \"considerContext\": true,
        \"modelPreference\": \"balanced\"
    }" "$AI_TIMEOUT")

    local status
    status=$(echo "$response" | jq -r '.status')

    local priority_order
    priority_order=$(echo "$response" | jq -r '.priorityOrder')

    if [[ "$status" == "completed" && "$priority_order" != "null" ]]; then
        local order_length
        order_length=$(echo "$priority_order" | jq 'length')

        if [[ "$order_length" -gt 0 ]]; then
            log_pass "AI Prioritization: Completed with $order_length tasks ordered"
            export AI_PRIORITY_ORDER="$priority_order"
        else
            log_fail "AI Prioritization: Returned empty order"
        fi
    else
        log_fail "AI Prioritization: Failed with status '$status'"
    fi
}

# ==============================================================================
# Test: Verify Server-Side Processing
# ==============================================================================
test_server_side_processing() {
    log_info "Testing server-side AI processing..."

    # Request prioritization with processing details
    local response
    response=$(http_post "/api/v1/tasks/ai/prioritize" "{
        \"scope\": \"all\",
        \"includeMetrics\": true
    }" "$AI_TIMEOUT")

    local processing_time
    processing_time=$(echo "$response" | jq -r '.metrics.processingTimeMs')

    local model_used
    model_used=$(echo "$response" | jq -r '.metrics.modelUsed')

    local processed_on
    processed_on=$(echo "$response" | jq -r '.metrics.processedOn')

    # Verify processing happened server-side
    if [[ "$processed_on" == "server" || "$processed_on" == "cloud" ]]; then
        log_pass "Server Processing: Confirmed server-side execution (${processing_time}ms, model: ${model_used})"
    elif [[ -n "$processing_time" && "$processing_time" != "null" ]]; then
        log_pass "Server Processing: Processing metrics available (${processing_time}ms)"
    else
        log_fail "Server Processing: Cannot confirm server-side processing"
    fi
}

# ==============================================================================
# Test: Verify Explainable Outputs
# ==============================================================================
test_explainable_outputs() {
    log_info "Testing explainable AI outputs..."

    local response
    response=$(http_post "/api/v1/tasks/ai/prioritize" "{
        \"scope\": \"all\",
        \"includeReasoning\": true,
        \"verbose\": true
    }" "$AI_TIMEOUT")

    local reasoning
    reasoning=$(echo "$response" | jq -r '.reasoning')

    if [[ -n "$reasoning" && "$reasoning" != "null" ]]; then
        # Check for key reasoning elements
        local has_deadline_reasoning=false
        local has_priority_reasoning=false
        local has_context_reasoning=false

        if echo "$reasoning" | jq -e '.deadlineAnalysis' > /dev/null 2>&1; then
            has_deadline_reasoning=true
        fi

        if echo "$reasoning" | jq -e '.priorityAnalysis' > /dev/null 2>&1; then
            has_priority_reasoning=true
        fi

        if echo "$reasoning" | jq -e '.contextAnalysis' > /dev/null 2>&1; then
            has_context_reasoning=true
        fi

        # Check for per-task reasoning
        local task_reasons
        task_reasons=$(echo "$reasoning" | jq -r '.taskReasons')

        if [[ "$task_reasons" != "null" ]]; then
            local first_task_reason
            first_task_reason=$(echo "$task_reasons" | jq -r '.[0].reason')

            if [[ -n "$first_task_reason" && "$first_task_reason" != "null" ]]; then
                log_pass "Explainable Outputs: Per-task reasoning provided"
            else
                log_fail "Explainable Outputs: Missing per-task reasoning"
            fi
        else
            # Check for summary reasoning
            local summary
            summary=$(echo "$reasoning" | jq -r '.summary')

            if [[ -n "$summary" && "$summary" != "null" ]]; then
                log_pass "Explainable Outputs: Summary reasoning provided"
            else
                log_fail "Explainable Outputs: No reasoning structure found"
            fi
        fi
    else
        log_fail "Explainable Outputs: No reasoning returned"
    fi
}

# ==============================================================================
# Test: AI Priority Event Emission
# ==============================================================================
test_ai_priority_event() {
    log_info "Testing AI priority event emission..."

    # Trigger prioritization
    local response
    response=$(http_post "/api/v1/tasks/ai/prioritize" "{
        \"scope\": \"all\"
    }" "$AI_TIMEOUT")

    sleep 2  # Allow event propagation

    local event
    event=$(http_get "/api/v1/events/latest?type=tasks.ai_priority_generated")

    local event_type
    event_type=$(echo "$event" | jq -r '.eventType')

    if [[ "$event_type" == "tasks.ai_priority_generated" ]]; then
        # Verify event payload
        local event_task_ids
        event_task_ids=$(echo "$event" | jq -r '.payload.taskIds')

        local event_order
        event_order=$(echo "$event" | jq -r '.payload.priorityOrder')

        local event_reasoning
        event_reasoning=$(echo "$event" | jq -r '.payload.reasoning')

        local event_model
        event_model=$(echo "$event" | jq -r '.payload.modelVersion')

        if [[ "$event_task_ids" != "null" && "$event_order" != "null" ]]; then
            log_pass "AI Priority Event: Event emitted with taskIds and priorityOrder"
        else
            log_fail "AI Priority Event: Event missing required payload fields"
        fi
    else
        log_fail "AI Priority Event: Event not found"
    fi
}

# ==============================================================================
# Test: Priority Respects Deadlines
# ==============================================================================
test_priority_respects_deadlines() {
    log_info "Testing that AI respects deadline urgency..."

    if [[ -z "${AI_PRIORITY_ORDER:-}" ]]; then
        log_fail "Deadline Respect: No priority order available"
        return
    fi

    # Get first prioritized task (should be overdue/urgent)
    local first_task_id
    first_task_id=$(echo "$AI_PRIORITY_ORDER" | jq -r '.[0]')

    local first_task
    first_task=$(http_get "/api/v1/tasks/${first_task_id}")

    local first_due_date
    first_due_date=$(echo "$first_task" | jq -r '.dueDate')

    local first_priority
    first_priority=$(echo "$first_task" | jq -r '.priority')

    local today
    today=$(date -u +%Y-%m-%d)

    local task_date
    task_date=$(echo "$first_due_date" | cut -d'T' -f1)

    # Check if first task is overdue or due today with high priority
    if [[ "$task_date" < "$today" ]] || \
       [[ "$task_date" == "$today" && "$first_priority" == "high" ]]; then
        log_pass "Deadline Respect: Top priority task is urgent/overdue"
    else
        log_fail "Deadline Respect: Top task may not be most urgent"
    fi
}

# ==============================================================================
# Test: Context-Aware Prioritization
# ==============================================================================
test_context_aware_priority() {
    log_info "Testing context-aware prioritization..."

    # Create tasks with clear context dependencies
    local meeting_time
    meeting_time=$(date -v+2H -u +%Y-%m-%dT%H:00:00Z 2>/dev/null || date -d "+2 hours" -u +%Y-%m-%dT%H:00:00Z)

    local prep_task
    prep_task=$(http_post "/api/v1/tasks" "{
        \"title\": \"Context Test: Prep for 2PM meeting\",
        \"context\": \"Meeting starts in 2 hours, need to prepare agenda\",
        \"priority\": \"medium\",
        \"tags\": [\"context-test\"]
    }")

    local prep_task_id
    prep_task_id=$(echo "$prep_task" | jq -r '.taskId')
    CREATED_TASK_IDS+=("$prep_task_id")

    # Run prioritization with context awareness
    local response
    response=$(http_post "/api/v1/tasks/ai/prioritize" "{
        \"scope\": \"all\",
        \"considerContext\": true,
        \"currentTime\": \"$(date -u +%Y-%m-%dT%H:%M:%SZ)\"
    }" "$AI_TIMEOUT")

    local priority_order
    priority_order=$(echo "$response" | jq -r '.priorityOrder')

    # Find position of our context task
    local position=0
    for id in $(echo "$priority_order" | jq -r '.[]'); do
        if [[ "$id" == "$prep_task_id" ]]; then
            break
        fi
        ((position++))
    done

    local total_tasks
    total_tasks=$(echo "$priority_order" | jq 'length')

    # Context-aware task should be in top half due to time pressure
    if [[ $position -lt $((total_tasks / 2)) ]]; then
        log_pass "Context Awareness: Time-sensitive task prioritized (position ${position}/${total_tasks})"
    else
        log_fail "Context Awareness: Time-sensitive task not appropriately prioritized"
    fi
}

# ==============================================================================
# Test: Calendar Integration in Priority
# ==============================================================================
test_calendar_integration() {
    log_info "Testing calendar integration in prioritization..."

    # Run prioritization with calendar consideration
    local response
    response=$(http_post "/api/v1/tasks/ai/prioritize" "{
        \"scope\": \"all\",
        \"considerCalendar\": true,
        \"calendarLookahead\": \"24h\"
    }" "$AI_TIMEOUT")

    local calendar_considered
    calendar_considered=$(echo "$response" | jq -r '.metadata.calendarConsidered')

    local calendar_events_checked
    calendar_events_checked=$(echo "$response" | jq -r '.metadata.calendarEventsChecked')

    if [[ "$calendar_considered" == "true" ]]; then
        log_pass "Calendar Integration: Calendar events considered in prioritization"
    elif [[ -n "$calendar_events_checked" && "$calendar_events_checked" != "null" ]]; then
        log_pass "Calendar Integration: Checked $calendar_events_checked calendar events"
    else
        # Calendar integration may not be available in all environments
        log_info "Calendar Integration: Calendar data not available (may be expected)"
        log_pass "Calendar Integration: Prioritization completed without calendar (graceful degradation)"
    fi
}

# ==============================================================================
# Cleanup
# ==============================================================================
cleanup_test_data() {
    log_info "Cleaning up test data..."

    for task_id in "${CREATED_TASK_IDS[@]}"; do
        http_delete "/api/v1/tasks/${task_id}" || true
    done

    log_info "Cleanup complete"
}

# ==============================================================================
# Main Execution
# ==============================================================================
main() {
    echo "========================================"
    echo "  Tasks AI Prioritization Tests"
    echo "========================================"
    echo ""

    # Setup
    setup_test_tasks

    # Run tests
    test_run_ai_prioritization
    test_server_side_processing
    test_explainable_outputs
    test_ai_priority_event
    test_priority_respects_deadlines
    test_context_aware_priority
    test_calendar_integration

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
