#!/bin/bash
#
# Tasks App Window E - Dashboard Verification
# Verifies all Window E events appear correctly in the dashboard
#
# Verification Checklist (E5):
#   - session_started: sessionId, deviceId
#   - task_created: taskId, title, dueDate, priority
#   - task_updated: taskId, changes
#   - task_completed: taskId, completedAt
#   - list_created: listId, name
#   - subtask_created: subtaskId, parentTaskId
#   - subtask_completed: subtaskId, completedAt
#   - attachment_uploaded: attachmentId, blobRef
#   - calendar_sync_enabled: calendarId
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/http.sh"
load_env

echo ""
echo "============================================================"
echo "  TASKS APP - WINDOW E DASHBOARD VERIFICATION"
echo "  Section E5: Complete Event Verification"
echo "============================================================"
echo ""

# Track verification results
VERIFIED=0
MISSING=0
WARNINGS=0

# Expected event types and minimum counts for Window E
declare -A EXPECTED_EVENTS=(
    ["tasks.session_started"]=1
    ["tasks.task_created"]=1
    ["tasks.task_updated"]=1
    ["tasks.task_completed"]=1
    ["tasks.list_created"]=1
    ["tasks.subtask_created"]=2
    ["tasks.subtask_completed"]=1
    ["tasks.attachment_uploaded"]=1
    ["tasks.calendar_sync_enabled"]=1
)

# Required fields for each event type
declare -A REQUIRED_FIELDS=(
    ["tasks.session_started"]="sessionId,deviceId"
    ["tasks.task_created"]="taskId,title,dueDate,priority"
    ["tasks.task_updated"]="taskId,changes"
    ["tasks.task_completed"]="taskId,completedAt"
    ["tasks.list_created"]="listId,name"
    ["tasks.subtask_created"]="subtaskId,parentTaskId"
    ["tasks.subtask_completed"]="subtaskId,completedAt"
    ["tasks.attachment_uploaded"]="attachmentId,blobRef"
    ["tasks.calendar_sync_enabled"]="calendarId"
)

# ==============================================================
# Step 1: Fetch Tasks Events
# ==============================================================
print_step "1" "Fetching tasks.* events from dashboard"

if [[ -z "${ADMIN_API_KEY:-}" ]]; then
    print_info "ADMIN_API_KEY not set - using standard events list endpoint"

    # Use standard events list endpoint
    response=$(http_get "${PATH_EVENTS_LIST}?category=tasks&limit=100" 2>/dev/null || echo '{"events":[]}')
    status=$(get_status "$response")
    body=$(get_body "$response")
else
    print_info "Using admin endpoint for event retrieval"

    # Use admin endpoint for more detailed data
    response=$(http_admin_get "${PATH_ADMIN_RECENT}?category=tasks&limit=100" 2>/dev/null || echo '{"events":[]}')
    status=$(get_status "$response")
    body=$(get_body "$response")
fi

if [[ "$status" != "200" ]]; then
    print_failure "Failed to fetch events (status: $status)"
    echo "Response: $body"
    exit 1
fi

# Parse events
events_json="$body"
total_events=$(echo "$events_json" | jq -r '.events | length' 2>/dev/null || echo "0")

print_info "Found $total_events tasks events in dashboard"
echo ""

# ==============================================================
# Step 2: Verify Event Types and Counts
# ==============================================================
print_step "2" "Verifying event types and counts"

for event_type in "${!EXPECTED_EVENTS[@]}"; do
    expected_count="${EXPECTED_EVENTS[$event_type]}"

    # Count events of this type
    actual_count=$(echo "$events_json" | jq -r "[.events[] | select(.type == \"$event_type\")] | length" 2>/dev/null || echo "0")

    if [[ "$actual_count" -ge "$expected_count" ]]; then
        print_success "$event_type: $actual_count (expected >= $expected_count)"
        ((VERIFIED++))
    else
        print_failure "$event_type: $actual_count (expected >= $expected_count)"
        ((MISSING++))
    fi
done

# ==============================================================
# Step 3: Verify Required Fields
# ==============================================================
print_step "3" "Verifying required fields"

for event_type in "${!REQUIRED_FIELDS[@]}"; do
    required_fields="${REQUIRED_FIELDS[$event_type]}"

    # Get first event of this type
    event=$(echo "$events_json" | jq -r "[.events[] | select(.type == \"$event_type\")][0]" 2>/dev/null || echo "null")

    if [[ "$event" == "null" || -z "$event" ]]; then
        print_info "$event_type: No events to verify fields"
        continue
    fi

    echo ""
    print_info "Verifying $event_type fields:"

    # Check each required field
    IFS=',' read -ra fields <<< "$required_fields"
    field_errors=0

    for field in "${fields[@]}"; do
        # Check if field exists in data
        field_value=$(echo "$event" | jq -r ".data.$field // empty" 2>/dev/null || echo "")

        if [[ -n "$field_value" && "$field_value" != "null" ]]; then
            # Truncate long values
            if [[ ${#field_value} -gt 50 ]]; then
                display_value="${field_value:0:47}..."
            else
                display_value="$field_value"
            fi
            echo -e "  ${GREEN}[OK]${NC} $field: $display_value"
        else
            echo -e "  ${RED}[MISSING]${NC} $field"
            ((field_errors++))
        fi
    done

    if [[ $field_errors -gt 0 ]]; then
        ((WARNINGS++))
    fi
done

# ==============================================================
# Step 4: Verify TraceId Consistency
# ==============================================================
print_step "4" "Verifying traceId consistency"

trace_ids=$(echo "$events_json" | jq -r '[.events[].traceId | select(. != null)] | unique | .[]' 2>/dev/null || echo "")

if [[ -n "$trace_ids" ]]; then
    trace_count=$(echo "$trace_ids" | wc -l | tr -d ' ')
    print_info "Found $trace_count unique traceId(s):"

    echo "$trace_ids" | while read -r tid; do
        if [[ -n "$tid" ]]; then
            events_with_tid=$(echo "$events_json" | jq -r "[.events[] | select(.traceId == \"$tid\")] | length" 2>/dev/null)

            # Check if traceId matches expected format: tasks-test-YYYYMMDD-<short>
            if [[ "$tid" =~ ^tasks-test-[0-9]{8}-[a-z0-9]{4}$ ]]; then
                echo -e "  ${GREEN}[OK]${NC} $tid: $events_with_tid events (format valid)"
            else
                echo -e "  ${YELLOW}[WARN]${NC} $tid: $events_with_tid events (format may not match spec)"
            fi
        fi
    done
else
    print_info "No traceId found on events"
fi

# ==============================================================
# Step 5: Verify Task Lifecycle
# ==============================================================
print_step "5" "Verifying task lifecycle consistency"

# Get task IDs from created events
created_task_ids=$(echo "$events_json" | jq -r '.events[] | select(.type == "tasks.task_created") | .data.taskId' 2>/dev/null | sort -u)

# Get task IDs from completed events
completed_task_ids=$(echo "$events_json" | jq -r '.events[] | select(.type == "tasks.task_completed") | .data.taskId' 2>/dev/null | sort -u)

# Get task IDs from updated events
updated_task_ids=$(echo "$events_json" | jq -r '.events[] | select(.type == "tasks.task_updated") | .data.taskId' 2>/dev/null | sort -u)

lifecycle_verified=0

if [[ -n "$created_task_ids" ]]; then
    echo ""
    print_info "Task lifecycle verification:"

    while IFS= read -r task_id; do
        if [[ -n "$task_id" ]]; then
            was_created="yes"
            was_updated=$(echo "$updated_task_ids" | grep -q "$task_id" && echo "yes" || echo "no")
            was_completed=$(echo "$completed_task_ids" | grep -q "$task_id" && echo "yes" || echo "no")

            status_str="created"
            [[ "$was_updated" == "yes" ]] && status_str="$status_str -> updated"
            [[ "$was_completed" == "yes" ]] && status_str="$status_str -> completed"

            if [[ "$was_updated" == "yes" && "$was_completed" == "yes" ]]; then
                echo -e "  ${GREEN}[COMPLETE]${NC} $task_id: $status_str"
                ((lifecycle_verified++))
            elif [[ "$was_completed" == "yes" ]]; then
                echo -e "  ${GREEN}[OK]${NC} $task_id: $status_str"
                ((lifecycle_verified++))
            else
                echo -e "  ${YELLOW}[PARTIAL]${NC} $task_id: $status_str"
            fi
        fi
    done <<< "$created_task_ids"
fi

# ==============================================================
# Step 6: Verify Subtask Behavior
# ==============================================================
print_step "6" "Verifying subtask behavior"

# Get parent task IDs from subtask events
parent_task_ids=$(echo "$events_json" | jq -r '.events[] | select(.type == "tasks.subtask_created") | .data.parentTaskId' 2>/dev/null | sort -u)

# Get completed subtask parent IDs
completed_subtask_parents=$(echo "$events_json" | jq -r '.events[] | select(.type == "tasks.subtask_completed") | .data.parentTaskId' 2>/dev/null | sort -u)

if [[ -n "$parent_task_ids" ]]; then
    print_info "Checking subtask-parent relationships:"

    while IFS= read -r parent_id; do
        if [[ -n "$parent_id" ]]; then
            subtask_count=$(echo "$events_json" | jq -r "[.events[] | select(.type == \"tasks.subtask_created\" and .data.parentTaskId == \"$parent_id\")] | length" 2>/dev/null)

            completed_subtask_count=$(echo "$events_json" | jq -r "[.events[] | select(.type == \"tasks.subtask_completed\" and .data.parentTaskId == \"$parent_id\")] | length" 2>/dev/null)

            parent_completed=$(echo "$events_json" | jq -r ".events[] | select(.type == \"tasks.task_completed\" and .data.taskId == \"$parent_id\") | .data.taskId" 2>/dev/null | head -1)

            echo "  Parent: $parent_id"
            echo "    -> Subtasks created: $subtask_count"
            echo "    -> Subtasks completed: $completed_subtask_count"

            if [[ -n "$parent_completed" ]]; then
                echo -e "    -> ${YELLOW}Parent completed (may be auto-complete issue)${NC}"
            else
                echo -e "    -> ${GREEN}Parent NOT auto-completed (correct behavior)${NC}"
            fi
        fi
    done <<< "$parent_task_ids"
else
    print_info "No subtask events found"
fi

# ==============================================================
# Step 7: Verify Attachment Uses blobRef
# ==============================================================
print_step "7" "Verifying attachment uses blobRef (not base64)"

attachment_events=$(echo "$events_json" | jq -r '.events[] | select(.type == "tasks.attachment_uploaded")' 2>/dev/null)

if [[ -n "$attachment_events" && "$attachment_events" != "null" ]]; then
    has_blob_ref=$(echo "$attachment_events" | jq -r '.data.blobRef // empty' 2>/dev/null | head -1)
    has_base64=$(echo "$attachment_events" | jq -r '.data.base64 // .data.content // empty' 2>/dev/null | head -1)

    if [[ -n "$has_blob_ref" ]]; then
        print_success "Attachment uses blobRef: $has_blob_ref"
    else
        print_failure "Attachment missing blobRef"
        ((WARNINGS++))
    fi

    if [[ -n "$has_base64" ]]; then
        print_failure "Attachment contains base64/content (should not!)"
        ((WARNINGS++))
    else
        print_success "Attachment does NOT contain base64 (correct)"
    fi
else
    print_info "No attachment events to verify"
fi

# ==============================================================
# Step 8: Verify Calendar Sync
# ==============================================================
print_step "8" "Verifying calendar sync events"

# Check for calendar sync enabled
sync_enabled=$(echo "$events_json" | jq -r '.events[] | select(.type == "tasks.calendar_sync_enabled") | .data.calendarId' 2>/dev/null | head -1)

# Check for tasks with calendarEventId
synced_tasks=$(echo "$events_json" | jq -r '[.events[] | select(.type == "tasks.task_created" and .data.calendarEventId != null)] | length' 2>/dev/null || echo "0")

# Check for tasks without calendarEventId (after sync disabled)
unsynced_tasks=$(echo "$events_json" | jq -r '[.events[] | select(.type == "tasks.task_created" and .data.calendarEventId == null and .metadata.calendarSyncEnabled == false)] | length' 2>/dev/null || echo "0")

if [[ -n "$sync_enabled" ]]; then
    print_success "Calendar sync enabled for calendar: $sync_enabled"
else
    print_info "No calendar_sync_enabled event found"
fi

print_info "Tasks with calendarEventId: $synced_tasks"
print_info "Tasks without calendarEventId (sync disabled): $unsynced_tasks"

# ==============================================================
# Summary
# ==============================================================
echo ""
echo "============================================================"
echo "  WINDOW E DASHBOARD VERIFICATION SUMMARY"
echo "============================================================"
echo ""
print_info "Event Types Verified: $VERIFIED / ${#EXPECTED_EVENTS[@]}"
print_info "Event Types Missing: $MISSING"
print_info "Field Warnings: $WARNINGS"
print_info "Total Events Found: $total_events"
echo ""

# Window E Done Criteria Checklist
echo "Window E Done Criteria (E7):"
echo "============================================================"
echo ""
echo "Golden Flow (E2):"
[[ $(echo "$events_json" | jq -r '[.events[] | select(.type == "tasks.session_started")] | length' 2>/dev/null) -ge 1 ]] && echo "  [x] TASK-1: session_started" || echo "  [ ] TASK-1: session_started"
[[ $(echo "$events_json" | jq -r '[.events[] | select(.type == "tasks.task_created")] | length' 2>/dev/null) -ge 1 ]] && echo "  [x] TASK-2: task_created" || echo "  [ ] TASK-2: task_created"
[[ $(echo "$events_json" | jq -r '[.events[] | select(.type == "tasks.task_updated")] | length' 2>/dev/null) -ge 1 ]] && echo "  [x] TASK-3: task_updated" || echo "  [ ] TASK-3: task_updated"
[[ $(echo "$events_json" | jq -r '[.events[] | select(.type == "tasks.task_completed")] | length' 2>/dev/null) -ge 1 ]] && echo "  [x] TASK-4: task_completed" || echo "  [ ] TASK-4: task_completed"

echo ""
echo "Feature Tests (E3):"
[[ $(echo "$events_json" | jq -r '[.events[] | select(.type == "tasks.list_created")] | length' 2>/dev/null) -ge 1 ]] && echo "  [x] Lists: list_created" || echo "  [ ] Lists: list_created"
[[ $(echo "$events_json" | jq -r '[.events[] | select(.type == "tasks.subtask_created")] | length' 2>/dev/null) -ge 2 ]] && echo "  [x] Subtasks: subtask_created (x2)" || echo "  [ ] Subtasks: subtask_created (x2)"
[[ $(echo "$events_json" | jq -r '[.events[] | select(.type == "tasks.subtask_completed")] | length' 2>/dev/null) -ge 1 ]] && echo "  [x] Subtasks: subtask_completed" || echo "  [ ] Subtasks: subtask_completed"
[[ $(echo "$events_json" | jq -r '[.events[] | select(.type == "tasks.attachment_uploaded")] | length' 2>/dev/null) -ge 1 ]] && echo "  [x] Attachments: attachment_uploaded" || echo "  [ ] Attachments: attachment_uploaded"

echo ""
echo "Calendar Sync (E4):"
[[ $(echo "$events_json" | jq -r '[.events[] | select(.type == "tasks.calendar_sync_enabled")] | length' 2>/dev/null) -ge 1 ]] && echo "  [x] TASK-CAL-1: calendar_sync_enabled" || echo "  [ ] TASK-CAL-1: calendar_sync_enabled"
[[ $synced_tasks -ge 1 ]] && echo "  [x] TASK-CAL-2: task with calendarEventId" || echo "  [ ] TASK-CAL-2: task with calendarEventId"
[[ $unsynced_tasks -ge 1 ]] && echo "  [x] TASK-CAL-3: task without calendarEventId" || echo "  [ ] TASK-CAL-3: task without calendarEventId"

echo ""

# Save verification results
mkdir -p "$SPINE_STATE_DIR"
cat > "$SPINE_STATE_DIR/window_e_verification.json" <<EOF
{
    "verified": $VERIFIED,
    "missing": $MISSING,
    "warnings": $WARNINGS,
    "totalEvents": $total_events,
    "expectedEventTypes": ${#EXPECTED_EVENTS[@]},
    "timestamp": "$(get_iso_timestamp)"
}
EOF

if [[ $MISSING -eq 0 && $WARNINGS -eq 0 ]]; then
    print_success "All Window E events verified in dashboard!"
    echo ""
    echo "Window E Dashboard Verification: PASS"
    exit 0
elif [[ $MISSING -eq 0 ]]; then
    print_success "All event types present (with $WARNINGS warnings)"
    echo ""
    echo "Window E Dashboard Verification: PASS (with warnings)"
    exit 0
else
    print_failure "Some Window E events are missing from dashboard"
    echo ""
    echo "Window E Dashboard Verification: FAIL"
    exit 1
fi
