#!/bin/bash
# Step 05: Ingest Finance Event
# Tests ingestion of a financial transaction event

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/http.sh"
load_env

print_step "05" "Ingest Finance Event"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - cannot test authenticated endpoints"
    exit 1
fi

print_info "Ingesting finance event at ${PATH_EVENTS_INGEST}"

# Generate event data
event_id=$(generate_uuid)
timestamp=$(get_iso_timestamp)
transaction_id=$(generate_uuid)

request_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${event_id}",
            "type": "finance",
            "category": "transaction",
            "timestamp": "${timestamp}",
            "source": "orion-spine-test",
            "data": {
                "transactionId": "${transaction_id}",
                "transactionType": "purchase",
                "amount": 42.99,
                "currency": "USD",
                "merchantName": "Orion Test Merchant",
                "merchantCategory": "software",
                "accountType": "checking",
                "paymentMethod": "card",
                "status": "completed"
            },
            "metadata": {
                "testRun": true,
                "spineStep": "05"
            }
        }
    ]
}
EOF
)

print_info "Event ID: $event_id"
print_info "Transaction ID: $transaction_id"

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

print_success "Finance event ingested (status: $status)"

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
store_event_id "finance" "$event_id"
echo "$body" > "$SPINE_STATE_DIR/event_finance_response.json"

print_success "Step 05 complete"
exit 0
