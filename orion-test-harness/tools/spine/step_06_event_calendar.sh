#!/bin/bash
# Step 06: Ingest Calendar Event
# Tests ingestion of a calendar.event_created event with proper payload structure
# Payload: { title, startTime, endTime, location, isLocked, syncSource }

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/http.sh"
load_env

print_step "06" "Ingest Calendar Event"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - cannot test authenticated endpoints"
    exit 1
fi

print_info "Ingesting calendar.event_created at ${PATH_EVENTS_INGEST}"

# Generate event data
event_id=$(generate_uuid)
timestamp=$(get_iso_timestamp)
timestamp_ms=$(now)

# Calculate event times (meeting starting in 1 hour, lasting 30 minutes)
if [[ "$(uname)" == "Darwin" ]]; then
    start_time=$(date -u -v+1H +%Y-%m-%dT%H:%M:%SZ)
    end_time=$(date -u -v+90M +%Y-%m-%dT%H:%M:%SZ)
else
    start_time=$(date -u -d "+1 hour" +%Y-%m-%dT%H:%M:%SZ)
    end_time=$(date -u -d "+90 minutes" +%Y-%m-%dT%H:%M:%SZ)
fi

request_body=$(cat <<EOF
{
    "eventId": "${event_id}",
    "userId": "",
    "sourceApp": "calendar",
    "eventType": "calendar.event_created",
    "timestampMs": ${timestamp_ms},
    "privacyScope": "private",
    "consentVersion": "current",
    "idempotencyKey": "${event_id}",
    "payload": {
        "title": "Orion Spine Test Meeting",
        "startTime": "${start_time}",
        "endTime": "${end_time}",
        "location": "Virtual - https://meet.orion.app/spine-test",
        "isLocked": false,
        "syncSource": "google"
    },
    "metadata": {
        "testRun": true,
        "spineStep": "06"
    }
}
EOF
)

print_info "Event ID: $event_id"
print_info "Event Type: calendar.event_created"
print_info "Meeting time: $start_time"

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

print_success "Calendar event ingested (status: $status)"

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
store_event_id "calendar" "$event_id"
echo "$body" > "$SPINE_STATE_DIR/event_calendar_response.json"

print_success "Step 06 complete"
exit 0
