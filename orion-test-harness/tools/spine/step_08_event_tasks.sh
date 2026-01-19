#!/bin/bash
# Step 08: Ingest Tasks Event
# Tests ingestion of a tasks.task_created event with proper payload structure
# Payload: { title, dueDate, priority, listId, tags }

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/http.sh"
load_env

print_step "08" "Ingest Tasks Event"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - cannot test authenticated endpoints"
    exit 1
fi

print_info "Ingesting tasks.task_created at ${PATH_EVENTS_INGEST}"

# Generate event data
event_id=$(generate_uuid)
timestamp_ms=$(now)
list_id=$(generate_uuid)

# Calculate due date (3 days from now)
if [[ "$(uname)" == "Darwin" ]]; then
    due_date=$(date -u -v+3d +%Y-%m-%dT%H:%M:%SZ)
else
    due_date=$(date -u -d "+3 days" +%Y-%m-%dT%H:%M:%SZ)
fi

request_body=$(cat <<EOF
{
    "eventId": "${event_id}",
    "userId": "",
    "sourceApp": "tasks",
    "eventType": "tasks.task_created",
    "timestampMs": ${timestamp_ms},
    "privacyScope": "private",
    "consentVersion": "current",
    "idempotencyKey": "${event_id}",
    "payload": {
        "title": "Golden Spine Test Task",
        "dueDate": "${due_date}",
        "priority": "medium",
        "listId": "${list_id}",
        "tags": ["test", "automated", "spine"]
    },
    "metadata": {
        "testRun": true,
        "spineStep": "08"
    }
}
EOF
)

print_info "Event ID: $event_id"
print_info "Event Type: tasks.task_created"
print_info "List ID: $list_id"
print_info "Due date: $due_date"

# Make event ingest request
response=$(http_post "$PATH_EVENTS_INGEST" "$request_body")
status=$(get_status "$response")
body=$(get_body "$response")

# Validate response
if [[ "$status" != "200" && "$status" != "201" && "$status" != "202" ]]; then
    print_failure "Event ingest failed with status $status"
    echo "Response: $body"
    exit 1
fi

print_success "Tasks event ingested (status: $status)"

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
store_event_id "tasks" "$event_id"
echo "$body" > "$SPINE_STATE_DIR/event_tasks_response.json"

print_success "Step 08 complete"
exit 0
