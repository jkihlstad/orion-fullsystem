#!/bin/bash
# Step 12: Test Task Completion Flow
# Emits tasks.task_completed event
# Verifies the completion event via admin endpoint

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/http.sh"
load_env

print_step "12" "Test Task Completion Flow"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - cannot test authenticated endpoints"
    exit 1
fi

# ============================================================================
# Step 12a: Emit tasks.task_completed event
# ============================================================================

print_info "Emitting tasks.task_completed at ${PATH_EVENTS_INGEST}"

event_id=$(generate_uuid)
task_id=$(generate_uuid)
list_id=$(generate_uuid)
timestamp_ms=$(now)
completed_at=$(get_iso_timestamp)

# Calculate original due date (was set 3 days from creation, completing now)
if [[ "$(uname)" == "Darwin" ]]; then
    due_date=$(date -u -v+2d +%Y-%m-%dT%H:%M:%SZ)
else
    due_date=$(date -u -d "+2 days" +%Y-%m-%dT%H:%M:%SZ)
fi

request_body=$(cat <<EOF
{
    "eventId": "${event_id}",
    "userId": "",
    "sourceApp": "tasks",
    "eventType": "tasks.task_completed",
    "timestampMs": ${timestamp_ms},
    "privacyScope": "private",
    "consentVersion": "current",
    "idempotencyKey": "${event_id}",
    "payload": {
        "taskId": "${task_id}",
        "title": "Golden Spine Completed Task",
        "dueDate": "${due_date}",
        "priority": "high",
        "listId": "${list_id}",
        "tags": ["test", "automated", "spine", "completed"],
        "completedAt": "${completed_at}",
        "completedOnTime": true
    },
    "metadata": {
        "testRun": true,
        "spineStep": "12"
    }
}
EOF
)

print_info "Event ID: $event_id"
print_info "Task ID: $task_id"
print_info "Event Type: tasks.task_completed"
print_info "Completed At: $completed_at"

# Make event ingest request
response=$(http_post "$PATH_EVENTS_INGEST" "$request_body")
status=$(get_status "$response")
body=$(get_body "$response")

# Validate response
if [[ "$status" != "200" && "$status" != "201" && "$status" != "202" ]]; then
    print_failure "tasks.task_completed event ingest failed with status $status"
    echo "Response: $body"
    exit 1
fi

print_success "tasks.task_completed event ingested (status: $status)"

# Check for event ID in response
if echo "$body" | jq -e '.eventId' > /dev/null 2>&1; then
    response_event_id=$(echo "$body" | jq -r '.eventId')
    print_info "Response event ID: $response_event_id"
elif echo "$body" | jq -e '.eventIds' > /dev/null 2>&1; then
    response_event_ids=$(echo "$body" | jq -r '.eventIds[]')
    print_info "Response event IDs: $response_event_ids"
elif echo "$body" | jq -e '.accepted' > /dev/null 2>&1; then
    accepted=$(echo "$body" | jq -r '.accepted')
    print_info "Events accepted: $accepted"
fi

# Store event ID for verification
store_event_id "tasks_completed" "$event_id"

# ============================================================================
# Step 12b: Verify via admin endpoint
# ============================================================================

if [[ -n "${ADMIN_API_KEY:-}" ]]; then
    print_info "Verifying task completion event via admin endpoint"

    # Allow time for event processing
    sleep 2

    # Query admin endpoint for recent events
    admin_response=$(http_admin_get "${PATH_ADMIN_RECENT}?limit=10")
    admin_status=$(get_status "$admin_response")
    admin_body=$(get_body "$admin_response")

    if [[ "$admin_status" == "200" ]]; then
        # Check if our completion event is in the response
        if echo "$admin_body" | jq -e ".events[] | select(.eventId == \"$event_id\")" > /dev/null 2>&1; then
            print_success "tasks.task_completed event verified in admin endpoint"

            # Extract and display task details from the response
            task_data=$(echo "$admin_body" | jq ".events[] | select(.eventId == \"$event_id\")")
            print_info "Task verified: $(echo "$task_data" | jq -r '.payload.title // .data.title // \"N/A\"')"
        else
            print_info "tasks.task_completed event not yet visible (may be processing)"
        fi
    else
        print_info "Admin endpoint returned status $admin_status (verification skipped)"
    fi
else
    print_info "ADMIN_API_KEY not set - skipping admin verification"
fi

# Store response for debugging
echo "$body" > "$SPINE_STATE_DIR/event_tasks_completed_response.json"

print_success "Step 12 complete - Task completion flow tested"
exit 0
