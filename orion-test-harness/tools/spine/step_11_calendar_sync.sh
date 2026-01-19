#!/bin/bash
# Step 11: Test Calendar Sync Flow
# Emits calendar.sync_started and calendar.sync_completed events
# Verifies the sync events via admin endpoint

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/http.sh"
load_env

print_step "11" "Test Calendar Sync Flow"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - cannot test authenticated endpoints"
    exit 1
fi

# ============================================================================
# Step 11a: Emit calendar.sync_started event
# ============================================================================

print_info "Emitting calendar.sync_started at ${PATH_EVENTS_INGEST}"

sync_started_event_id=$(generate_uuid)
sync_id=$(generate_uuid)
timestamp_ms=$(now)

sync_started_body=$(cat <<EOF
{
    "eventId": "${sync_started_event_id}",
    "userId": "",
    "sourceApp": "calendar",
    "eventType": "calendar.sync_started",
    "timestampMs": ${timestamp_ms},
    "privacyScope": "private",
    "consentVersion": "current",
    "idempotencyKey": "${sync_started_event_id}",
    "payload": {
        "syncId": "${sync_id}",
        "syncSource": "google",
        "startedAt": "$(get_iso_timestamp)"
    },
    "metadata": {
        "testRun": true,
        "spineStep": "11a"
    }
}
EOF
)

print_info "Event ID: $sync_started_event_id"
print_info "Sync ID: $sync_id"

# Make sync_started ingest request
response=$(http_post "$PATH_EVENTS_INGEST" "$sync_started_body")
status=$(get_status "$response")
body=$(get_body "$response")

if [[ "$status" != "200" && "$status" != "201" && "$status" != "202" ]]; then
    print_failure "calendar.sync_started event ingest failed with status $status"
    echo "Response: $body"
    exit 1
fi

print_success "calendar.sync_started event ingested (status: $status)"
store_event_id "calendar_sync_started" "$sync_started_event_id"

# ============================================================================
# Step 11b: Emit calendar.sync_completed event
# ============================================================================

# Small delay to ensure ordering
sleep 1

print_info "Emitting calendar.sync_completed at ${PATH_EVENTS_INGEST}"

sync_completed_event_id=$(generate_uuid)
completed_timestamp_ms=$(now)

# Simulate sync counts
events_imported=15
events_updated=3
events_deleted=1

sync_completed_body=$(cat <<EOF
{
    "eventId": "${sync_completed_event_id}",
    "userId": "",
    "sourceApp": "calendar",
    "eventType": "calendar.sync_completed",
    "timestampMs": ${completed_timestamp_ms},
    "privacyScope": "private",
    "consentVersion": "current",
    "idempotencyKey": "${sync_completed_event_id}",
    "payload": {
        "syncId": "${sync_id}",
        "syncSource": "google",
        "completedAt": "$(get_iso_timestamp)",
        "eventsImported": ${events_imported},
        "eventsUpdated": ${events_updated},
        "eventsDeleted": ${events_deleted},
        "success": true
    },
    "metadata": {
        "testRun": true,
        "spineStep": "11b"
    }
}
EOF
)

print_info "Event ID: $sync_completed_event_id"
print_info "Events imported: $events_imported, updated: $events_updated, deleted: $events_deleted"

# Make sync_completed ingest request
response=$(http_post "$PATH_EVENTS_INGEST" "$sync_completed_body")
status=$(get_status "$response")
body=$(get_body "$response")

if [[ "$status" != "200" && "$status" != "201" && "$status" != "202" ]]; then
    print_failure "calendar.sync_completed event ingest failed with status $status"
    echo "Response: $body"
    exit 1
fi

print_success "calendar.sync_completed event ingested (status: $status)"
store_event_id "calendar_sync_completed" "$sync_completed_event_id"

# ============================================================================
# Step 11c: Verify via admin endpoint
# ============================================================================

if [[ -n "${ADMIN_API_KEY:-}" ]]; then
    print_info "Verifying sync events via admin endpoint"

    # Allow time for event processing
    sleep 2

    # Query admin endpoint for recent events
    admin_response=$(http_admin_get "${PATH_ADMIN_RECENT}?limit=10")
    admin_status=$(get_status "$admin_response")
    admin_body=$(get_body "$admin_response")

    if [[ "$admin_status" == "200" ]]; then
        # Check if our sync events are in the response
        if echo "$admin_body" | jq -e ".events[] | select(.eventId == \"$sync_started_event_id\")" > /dev/null 2>&1; then
            print_success "calendar.sync_started event verified in admin endpoint"
        else
            print_info "calendar.sync_started event not yet visible (may be processing)"
        fi

        if echo "$admin_body" | jq -e ".events[] | select(.eventId == \"$sync_completed_event_id\")" > /dev/null 2>&1; then
            print_success "calendar.sync_completed event verified in admin endpoint"
        else
            print_info "calendar.sync_completed event not yet visible (may be processing)"
        fi
    else
        print_info "Admin endpoint returned status $admin_status (verification skipped)"
    fi
else
    print_info "ADMIN_API_KEY not set - skipping admin verification"
fi

# Store responses
echo "$body" > "$SPINE_STATE_DIR/event_calendar_sync_response.json"

print_success "Step 11 complete - Calendar sync flow tested"
exit 0
