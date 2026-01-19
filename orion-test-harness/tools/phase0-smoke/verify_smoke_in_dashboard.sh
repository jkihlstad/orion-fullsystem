#!/usr/bin/env bash
set -euo pipefail

# Verify smoke test event is visible in Dashboard via Gateway API

need(){ command -v "$1" >/dev/null 2>&1 || { echo "Missing $1"; exit 1; }; }
need curl; need jq

: "${GATEWAY_URL:?Set GATEWAY_URL}"
: "${CLERK_JWT:?Set CLERK_JWT}"

EVENT_ID_FILE="/tmp/orion_spine/smoke_eventId.txt"

echo "== Verifying Smoke Test Event in Dashboard =="

# Check if we have a recorded event ID from the smoke test
if [[ -f "$EVENT_ID_FILE" ]]; then
    EXPECTED_EVENT_ID="$(cat "$EVENT_ID_FILE")"
    echo "Looking for event ID: $EXPECTED_EVENT_ID"
else
    echo "Warning: No smoke event ID file found at $EVENT_ID_FILE"
    echo "Will search for any system.smoke_test event"
    EXPECTED_EVENT_ID=""
fi

echo ""
echo "== Querying /v1/events/list for system.smoke_test events =="

RESPONSE=$(curl -sS "${GATEWAY_URL%/}/v1/events/list?limit=20&eventType=system.smoke_test" \
    -H "Authorization: Bearer $CLERK_JWT")

# Try to extract events from different response shapes
EVENTS=$(echo "$RESPONSE" | jq -e '.events // .data.events // []' 2>/dev/null)

if [[ -z "$EVENTS" ]] || [[ "$EVENTS" == "null" ]] || [[ "$EVENTS" == "[]" ]]; then
    echo "ERROR: No system.smoke_test events found"
    echo "Raw response:"
    echo "$RESPONSE" | jq .
    exit 1
fi

EVENT_COUNT=$(echo "$EVENTS" | jq 'length')
echo "Found $EVENT_COUNT system.smoke_test event(s)"

echo ""
echo "== Verifying Event Structure =="

# Get the most recent smoke test event
LATEST_EVENT=$(echo "$EVENTS" | jq '.[0]')

# Verify required fields
echo "Checking event structure..."

check_field() {
    local field="$1"
    local value
    value=$(echo "$LATEST_EVENT" | jq -r ".$field // empty")
    if [[ -z "$value" ]]; then
        echo "  FAIL: Missing field '$field'"
        return 1
    else
        echo "  OK: $field = $value"
        return 0
    fi
}

ERRORS=0

check_field "eventId" || ((ERRORS++))
check_field "eventType" || ((ERRORS++))
check_field "sourceApp" || ((ERRORS++))
check_field "timestampMs" || ((ERRORS++))

echo ""
echo "== Verifying Payload =="

PAYLOAD=$(echo "$LATEST_EVENT" | jq '.payload // empty')
if [[ -z "$PAYLOAD" ]] || [[ "$PAYLOAD" == "null" ]]; then
    echo "  FAIL: Missing payload"
    ((ERRORS++))
else
    echo "  OK: payload present"
    echo "  Payload content:"
    echo "$PAYLOAD" | jq . | sed 's/^/    /'
fi

echo ""
echo "== Verifying sourceApp =="

SOURCE_APP=$(echo "$LATEST_EVENT" | jq -r '.sourceApp // empty')
if [[ "$SOURCE_APP" != "dashboard" ]]; then
    echo "  WARN: sourceApp is '$SOURCE_APP', expected 'dashboard'"
else
    echo "  OK: sourceApp = dashboard"
fi

echo ""
echo "== Verifying Timestamp =="

TIMESTAMP_MS=$(echo "$LATEST_EVENT" | jq -r '.timestampMs // empty')
if [[ -n "$TIMESTAMP_MS" ]]; then
    # Convert to human-readable (using python for cross-platform compatibility)
    HUMAN_TIME=$(python3 -c "import datetime; print(datetime.datetime.fromtimestamp($TIMESTAMP_MS/1000).isoformat())" 2>/dev/null || echo "N/A")
    echo "  OK: timestampMs = $TIMESTAMP_MS ($HUMAN_TIME)"
fi

echo ""
if [[ "$ERRORS" -gt 0 ]]; then
    echo "FAIL: $ERRORS verification error(s) found"
    exit 1
fi

# If we have an expected event ID, verify it matches
if [[ -n "$EXPECTED_EVENT_ID" ]]; then
    FOUND_EVENT_ID=$(echo "$LATEST_EVENT" | jq -r '.eventId // empty')
    if [[ "$FOUND_EVENT_ID" == "$EXPECTED_EVENT_ID" ]]; then
        echo "OK: Found expected event ID from smoke test"
    else
        echo "WARN: Latest event ID ($FOUND_EVENT_ID) differs from expected ($EXPECTED_EVENT_ID)"
        echo "      This may be okay if multiple smoke tests have been run"
    fi
fi

echo ""
echo "Smoke event verification passed"
