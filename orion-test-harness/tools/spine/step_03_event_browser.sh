#!/bin/bash
# Step 03: Ingest Browser Event
# Tests ingestion of a browser history event

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/http.sh"
load_env

print_step "03" "Ingest Browser Event"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - cannot test authenticated endpoints"
    exit 1
fi

print_info "Ingesting browser event at ${PATH_EVENTS_INGEST}"

# Generate event data
event_id=$(generate_uuid)
timestamp=$(get_iso_timestamp)

request_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${event_id}",
            "type": "browser",
            "category": "browsing",
            "timestamp": "${timestamp}",
            "source": "orion-spine-test",
            "data": {
                "url": "https://example.com/spine-test",
                "title": "Orion Spine Test Page",
                "visitTime": "${timestamp}",
                "visitDuration": 120,
                "referrer": "https://orion.app",
                "browserName": "Chrome",
                "deviceType": "desktop"
            },
            "metadata": {
                "testRun": true,
                "spineStep": "03"
            }
        }
    ]
}
EOF
)

print_info "Event ID: $event_id"

# Make event ingest request
response=$(http_post "$PATH_EVENTS_INGEST" "$request_body")
status=$(get_status "$response")
body=$(get_body "$response")

# Validate response - accept 200, 201, or 202
if [[ "$status" != "200" && "$status" != "201" && "$status" != "202" ]]; then
    print_failure "Event ingest failed with status $status"
    echo "Response: $body"
    exit 1
fi

print_success "Browser event ingested (status: $status)"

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
store_event_id "browser" "$event_id"
echo "$body" > "$SPINE_STATE_DIR/event_browser_response.json"

print_success "Step 03 complete"
exit 0
