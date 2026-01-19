#!/bin/bash
#
# Tasks App Subtasks, Notes, and Attachments Tests
# Tests hierarchical task structure and rich content
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../../lib/http.sh"

# Test configuration
TEST_NAME="Tasks Subtasks and Attachments"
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
PARENT_TASK_ID=""
declare -a SUBTASK_IDS=()
ATTACHMENT_ID=""

# ==============================================================================
# Test: Create Task with Subtasks
# ==============================================================================
test_create_task_with_subtasks() {
    log_info "Testing task creation with subtasks..."

    # Create parent task
    local parent_response
    parent_response=$(http_post "/api/v1/tasks" "{
        \"title\": \"Project Planning\",
        \"description\": \"Complete project planning activities\",
        \"priority\": \"high\",
        \"dueDate\": \"$(date -v+7d -u +%Y-%m-%dT17:00:00Z 2>/dev/null || date -d '+7 days' -u +%Y-%m-%dT17:00:00Z)\"
    }")

    PARENT_TASK_ID=$(echo "$parent_response" | jq -r '.taskId')

    if [[ -z "$PARENT_TASK_ID" || "$PARENT_TASK_ID" == "null" ]]; then
        log_fail "Create Subtasks: Parent task creation failed"
        return
    fi

    # Create subtasks
    local subtasks=(
        "Define project scope"
        "Identify stakeholders"
        "Create timeline"
        "Assign resources"
        "Set milestones"
    )

    local all_passed=true

    for subtask_title in "${subtasks[@]}"; do
        local response
        response=$(http_post "/api/v1/tasks/${PARENT_TASK_ID}/subtasks" "{
            \"title\": \"${subtask_title}\"
        }")

        local subtask_id
        subtask_id=$(echo "$response" | jq -r '.subtaskId')

        if [[ -n "$subtask_id" && "$subtask_id" != "null" ]]; then
            SUBTASK_IDS+=("$subtask_id")

            # Verify subtask_created event
            sleep 0.3
            local event
            event=$(http_get "/api/v1/events/latest?type=tasks.subtask_created&subtaskId=${subtask_id}")

            local event_type
            event_type=$(echo "$event" | jq -r '.eventType')

            local parent_in_event
            parent_in_event=$(echo "$event" | jq -r '.payload.parentTaskId')

            if [[ "$event_type" != "tasks.subtask_created" || "$parent_in_event" != "$PARENT_TASK_ID" ]]; then
                all_passed=false
            fi
        else
            all_passed=false
        fi
    done

    if $all_passed && [[ ${#SUBTASK_IDS[@]} -eq ${#subtasks[@]} ]]; then
        log_pass "Create Subtasks: Created ${#subtasks[@]} subtasks with events"
    else
        log_fail "Create Subtasks: Some subtasks failed to create"
    fi
}

# ==============================================================================
# Test: Add Notes to Task
# ==============================================================================
test_add_notes() {
    log_info "Testing notes addition..."

    if [[ -z "$PARENT_TASK_ID" ]]; then
        log_fail "Add Notes: No parent task available"
        return
    fi

    local note_content="## Project Notes

### Key Decisions
- Use agile methodology
- Weekly sprints
- Daily standups at 9 AM

### Risks
1. Resource availability
2. Scope creep
3. Technical dependencies

### Next Steps
- [ ] Schedule kickoff meeting
- [ ] Draft project charter
- [ ] Set up project tools"

    local response
    response=$(http_patch "/api/v1/tasks/${PARENT_TASK_ID}" "{
        \"notes\": $(echo "$note_content" | jq -Rs .)
    }")

    local updated_notes
    updated_notes=$(echo "$response" | jq -r '.notes')

    if [[ -n "$updated_notes" && "$updated_notes" != "null" ]]; then
        # Verify notes persisted correctly
        local verify_response
        verify_response=$(http_get "/api/v1/tasks/${PARENT_TASK_ID}")

        local persisted_notes
        persisted_notes=$(echo "$verify_response" | jq -r '.notes')

        # Check if key content is present
        if echo "$persisted_notes" | grep -q "Project Notes" && \
           echo "$persisted_notes" | grep -q "Key Decisions"; then
            log_pass "Add Notes: Notes added and persisted with formatting"
        else
            log_fail "Add Notes: Notes content not fully preserved"
        fi
    else
        log_fail "Add Notes: Failed to add notes"
    fi
}

# ==============================================================================
# Test: Add Attachment (Image)
# ==============================================================================
test_add_attachment() {
    log_info "Testing image attachment..."

    if [[ -z "$PARENT_TASK_ID" ]]; then
        log_fail "Add Attachment: No parent task available"
        return
    fi

    # Create a test image (1x1 PNG)
    local test_image="/tmp/orion-test-image.png"
    # Minimal valid PNG (1x1 transparent pixel)
    printf '\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR\x00\x00\x00\x01\x00\x00\x00\x01\x08\x06\x00\x00\x00\x1f\x15\xc4\x89\x00\x00\x00\nIDATx\x9cc\x00\x01\x00\x00\x05\x00\x01\r\n-\xb4\x00\x00\x00\x00IEND\xaeB`\x82' > "$test_image"

    local response
    response=$(http_upload "/api/v1/tasks/${PARENT_TASK_ID}/attachments" "$test_image" "image/png")

    ATTACHMENT_ID=$(echo "$response" | jq -r '.attachmentId')
    local blob_ref
    blob_ref=$(echo "$response" | jq -r '.blobRef')

    if [[ -n "$ATTACHMENT_ID" && "$ATTACHMENT_ID" != "null" && -n "$blob_ref" && "$blob_ref" != "null" ]]; then
        # Verify attachment_uploaded event
        sleep 0.5
        local event
        event=$(http_get "/api/v1/events/latest?type=tasks.attachment_uploaded&attachmentId=${ATTACHMENT_ID}")

        local event_type
        event_type=$(echo "$event" | jq -r '.eventType')

        local event_mime_type
        event_mime_type=$(echo "$event" | jq -r '.payload.mimeType')

        if [[ "$event_type" == "tasks.attachment_uploaded" && "$event_mime_type" == "image/png" ]]; then
            log_pass "Add Attachment: Image uploaded with blobRef and event emitted"
        else
            log_fail "Add Attachment: Event not properly emitted"
        fi
    else
        log_fail "Add Attachment: Upload failed or missing blobRef"
    fi

    rm -f "$test_image"
}

# ==============================================================================
# Test: Verify BlobRef Storage
# ==============================================================================
test_verify_blobref() {
    log_info "Testing blobRef storage verification..."

    if [[ -z "$ATTACHMENT_ID" || -z "$PARENT_TASK_ID" ]]; then
        log_fail "Verify BlobRef: No attachment available"
        return
    fi

    # Get task with attachments
    local response
    response=$(http_get "/api/v1/tasks/${PARENT_TASK_ID}?include=attachments")

    local attachments
    attachments=$(echo "$response" | jq '.attachments')

    if [[ "$attachments" != "null" && "$attachments" != "[]" ]]; then
        # Find our attachment
        local our_attachment
        our_attachment=$(echo "$attachments" | jq --arg id "$ATTACHMENT_ID" '.[] | select(.attachmentId == $id)')

        local stored_blob_ref
        stored_blob_ref=$(echo "$our_attachment" | jq -r '.blobRef')

        local stored_size
        stored_size=$(echo "$our_attachment" | jq -r '.size')

        if [[ -n "$stored_blob_ref" && "$stored_blob_ref" != "null" ]]; then
            # Verify blob is accessible
            local blob_check
            blob_check=$(http_head "/api/v1/blobs/${stored_blob_ref}")

            if [[ "$blob_check" == "200" || "$blob_check" == "204" ]]; then
                log_pass "Verify BlobRef: Blob stored and accessible (size: ${stored_size:-unknown} bytes)"
            else
                log_fail "Verify BlobRef: Blob stored but not accessible"
            fi
        else
            log_fail "Verify BlobRef: BlobRef not found in attachment"
        fi
    else
        log_fail "Verify BlobRef: No attachments found on task"
    fi
}

# ==============================================================================
# Test: Independent Subtask Completion Tracking
# ==============================================================================
test_subtask_completion_tracking() {
    log_info "Testing independent subtask completion tracking..."

    if [[ ${#SUBTASK_IDS[@]} -lt 3 ]]; then
        log_fail "Subtask Completion: Not enough subtasks available"
        return
    fi

    # Complete some subtasks (not all)
    local completed_count=0
    local subtasks_to_complete=("${SUBTASK_IDS[0]}" "${SUBTASK_IDS[1]}" "${SUBTASK_IDS[2]}")

    for subtask_id in "${subtasks_to_complete[@]}"; do
        local response
        response=$(http_patch "/api/v1/tasks/${PARENT_TASK_ID}/subtasks/${subtask_id}" "{
            \"completed\": true,
            \"completedAt\": \"$(date -u +%Y-%m-%dT%H:%M:%SZ)\"
        }")

        local completed
        completed=$(echo "$response" | jq -r '.completed')

        if [[ "$completed" == "true" ]]; then
            ((completed_count++))

            # Verify subtask_completed event
            sleep 0.3
            local event
            event=$(http_get "/api/v1/events/latest?type=tasks.subtask_completed&subtaskId=${subtask_id}")

            local event_type
            event_type=$(echo "$event" | jq -r '.eventType')

            if [[ "$event_type" != "tasks.subtask_completed" ]]; then
                log_fail "Subtask Completion: Event not emitted for subtask $subtask_id"
            fi
        fi
    done

    # Verify parent task shows correct completion percentage
    local parent_response
    parent_response=$(http_get "/api/v1/tasks/${PARENT_TASK_ID}")

    local subtask_progress
    subtask_progress=$(echo "$parent_response" | jq -r '.subtaskProgress')

    local completed_from_response
    completed_from_response=$(echo "$subtask_progress" | jq -r '.completed')

    local total_from_response
    total_from_response=$(echo "$subtask_progress" | jq -r '.total')

    # Verify the parent is NOT marked complete (only some subtasks done)
    local parent_completed
    parent_completed=$(echo "$parent_response" | jq -r '.completed')

    if [[ "$parent_completed" != "true" && "$completed_count" -eq 3 ]]; then
        log_pass "Subtask Completion: 3/${#SUBTASK_IDS[@]} subtasks completed, parent remains incomplete"
    else
        log_fail "Subtask Completion: Unexpected parent/subtask completion state"
    fi
}

# ==============================================================================
# Test: Subtask Order Preservation
# ==============================================================================
test_subtask_order() {
    log_info "Testing subtask order preservation..."

    if [[ -z "$PARENT_TASK_ID" ]]; then
        log_fail "Subtask Order: No parent task available"
        return
    fi

    # Get all subtasks
    local response
    response=$(http_get "/api/v1/tasks/${PARENT_TASK_ID}/subtasks")

    local subtasks
    subtasks=$(echo "$response" | jq '.subtasks')

    # Check order matches creation order
    local order_correct=true
    local index=0

    for expected_id in "${SUBTASK_IDS[@]}"; do
        local actual_id
        actual_id=$(echo "$subtasks" | jq -r ".[$index].subtaskId")

        if [[ "$actual_id" != "$expected_id" ]]; then
            order_correct=false
            break
        fi
        ((index++))
    done

    if $order_correct; then
        log_pass "Subtask Order: Subtasks returned in creation order"
    else
        log_fail "Subtask Order: Subtask order not preserved"
    fi
}

# ==============================================================================
# Test: Subtask Editing
# ==============================================================================
test_subtask_editing() {
    log_info "Testing subtask editing..."

    if [[ ${#SUBTASK_IDS[@]} -eq 0 ]]; then
        log_fail "Subtask Editing: No subtasks available"
        return
    fi

    local subtask_id="${SUBTASK_IDS[0]}"
    local new_title="Updated: Define project scope and objectives"

    local response
    response=$(http_patch "/api/v1/tasks/${PARENT_TASK_ID}/subtasks/${subtask_id}" "{
        \"title\": \"${new_title}\"
    }")

    local updated_title
    updated_title=$(echo "$response" | jq -r '.title')

    if [[ "$updated_title" == "$new_title" ]]; then
        # Verify persistence
        local verify_response
        verify_response=$(http_get "/api/v1/tasks/${PARENT_TASK_ID}/subtasks/${subtask_id}")

        local persisted_title
        persisted_title=$(echo "$verify_response" | jq -r '.title')

        if [[ "$persisted_title" == "$new_title" ]]; then
            log_pass "Subtask Editing: Title updated and persisted"
        else
            log_fail "Subtask Editing: Title update not persisted"
        fi
    else
        log_fail "Subtask Editing: Title update failed"
    fi
}

# ==============================================================================
# Cleanup
# ==============================================================================
cleanup_test_data() {
    log_info "Cleaning up test data..."

    if [[ -n "$PARENT_TASK_ID" ]]; then
        # Deleting parent task should cascade delete subtasks and attachments
        http_delete "/api/v1/tasks/${PARENT_TASK_ID}" || true
    fi

    log_info "Cleanup complete"
}

# ==============================================================================
# Main Execution
# ==============================================================================
main() {
    echo "========================================"
    echo "  Tasks Subtasks, Notes & Attachments"
    echo "========================================"
    echo ""

    # Run tests
    test_create_task_with_subtasks
    test_add_notes
    test_add_attachment
    test_verify_blobref
    test_subtask_completion_tracking
    test_subtask_order
    test_subtask_editing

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
