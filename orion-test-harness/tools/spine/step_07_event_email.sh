#!/bin/bash
# Step 07: Ingest Email Event
# Tests ingestion of an email event

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/http.sh"
load_env

print_step "07" "Ingest Email Event"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - cannot test authenticated endpoints"
    exit 1
fi

print_info "Ingesting email event at ${PATH_EVENTS_INGEST}"

# Generate event data
event_id=$(generate_uuid)
timestamp=$(get_iso_timestamp)
message_id=$(generate_uuid)
thread_id=$(generate_uuid)

request_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${event_id}",
            "type": "email",
            "category": "correspondence",
            "timestamp": "${timestamp}",
            "source": "orion-spine-test",
            "data": {
                "messageId": "${message_id}",
                "threadId": "${thread_id}",
                "subject": "Orion Golden Spine Test Email",
                "from": "spine-test@orion.app",
                "to": ["recipient@example.com"],
                "cc": [],
                "bcc": [],
                "direction": "sent",
                "hasAttachments": false,
                "attachmentCount": 0,
                "isRead": true,
                "isStarred": false,
                "labels": ["test", "automated"],
                "provider": "gmail",
                "snippet": "This is an automated test email for the Golden Spine validation suite..."
            },
            "metadata": {
                "testRun": true,
                "spineStep": "07"
            }
        }
    ]
}
EOF
)

print_info "Event ID: $event_id"
print_info "Message ID: $message_id"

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

print_success "Email event ingested (status: $status)"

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
store_event_id "email" "$event_id"
echo "$body" > "$SPINE_STATE_DIR/event_email_response.json"

print_success "Step 07 complete"
exit 0
