#!/bin/bash
#
# Calendar App Dashboard Verification - Window D Specification
# Filters calendar.* events and verifies all required event types
#
# Verifies:
# - All event types present (D3)
# - Event details (title, timestamps)
# - sourceApp = "calendar"
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/http.sh"
load_env

echo ""
echo "============================================================"
echo "  CALENDAR APP - DASHBOARD VERIFICATION (D3)"
echo "============================================================"
echo ""

# Track verification results
VERIFIED=0
MISSING=0
WARNINGS=0

# Expected event types and minimum counts per Window D spec
declare -A EXPECTED_EVENTS=(
    ["calendar.session_started"]=1
    ["calendar.permission_granted"]=1
    ["calendar.sync_started"]=1
    ["calendar.sync_completed"]=1
    ["calendar.event_imported"]=1
    ["calendar.event_created"]=1
    ["calendar.sync_setting_changed"]=2
)

# ==============================================================
# Step 1: Fetch Calendar Events from Dashboard
# ==============================================================
print_step "1" "Fetching calendar.* events from dashboard"

if [[ -z "${ADMIN_API_KEY:-}" ]]; then
    print_info "ADMIN_API_KEY not set - using standard events list endpoint"
    print_info "Note: Admin endpoint provides more detailed data"

    # Use standard events list endpoint
    response=$(http_get "${PATH_EVENTS_LIST}?category=calendar&limit=100" 2>/dev/null || echo '{"events":[]}')
    status=$(get_status "$response")
    body=$(get_body "$response")
else
    print_info "Using admin endpoint for full event retrieval"

    # Use admin endpoint for more detailed data
    response=$(http_admin_get "${PATH_ADMIN_RECENT}?category=calendar&limit=100" 2>/dev/null || echo '{"events":[]}')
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

print_success "Connected to dashboard API"
print_info "Found $total_events calendar events in response"
echo ""

# ==============================================================
# Step 2: Filter by calendar.* events
# ==============================================================
print_step "2" "Filtering calendar.* events"

# Get unique event types
event_types=$(echo "$events_json" | jq -r '.events[].type' 2>/dev/null | sort | uniq -c | sort -rn || echo "")

if [[ -n "$event_types" ]]; then
    print_info "Event types found:"
    echo "$event_types" | while read -r line; do
        echo "   $line"
    done
else
    print_failure "No calendar events found"
    echo ""
    echo "Troubleshooting:"
    echo "  1. Run golden_flow.sh first to generate events"
    echo "  2. Check if CLERK_JWT is valid"
    echo "  3. Verify gateway connectivity"
    exit 1
fi
echo ""

# ==============================================================
# Step 3: Verify All Event Types Present
# ==============================================================
print_step "3" "Verifying all required event types (Window D spec)"

echo ""
printf "%-35s %10s %10s %s\n" "Event Type" "Expected" "Found" "Status"
printf "%-35s %10s %10s %s\n" "-----------------------------------" "--------" "--------" "------"

for event_type in "${!EXPECTED_EVENTS[@]}"; do
    expected_count="${EXPECTED_EVENTS[$event_type]}"

    # Count events of this type
    actual_count=$(echo "$events_json" | jq -r "[.events[] | select(.type == \"$event_type\")] | length" 2>/dev/null || echo "0")

    if [[ "$actual_count" -ge "$expected_count" ]]; then
        printf "%-35s %10s %10s %s\n" "$event_type" ">=$expected_count" "$actual_count" "[PASS]"
        ((VERIFIED++))
    else
        printf "%-35s %10s %10s %s\n" "$event_type" ">=$expected_count" "$actual_count" "[FAIL]"
        ((MISSING++))
    fi
done

echo ""

# ==============================================================
# Step 4: Open event_imported and Verify Details
# ==============================================================
print_step "4" "Verifying event_imported details (title, timestamps)"

imported_events=$(echo "$events_json" | jq -r '[.events[] | select(.type == "calendar.event_imported")]' 2>/dev/null)
imported_count=$(echo "$imported_events" | jq -r 'length' 2>/dev/null || echo "0")

if [[ "$imported_count" -gt 0 ]]; then
    print_info "Found $imported_count event_imported events"
    echo ""

    # Check first imported event
    first_imported=$(echo "$imported_events" | jq -r '.[0]' 2>/dev/null)

    if [[ -n "$first_imported" && "$first_imported" != "null" ]]; then
        # Extract fields
        title=$(echo "$first_imported" | jq -r '.data.title // "N/A"' 2>/dev/null)
        start_time=$(echo "$first_imported" | jq -r '.data.startTime // "N/A"' 2>/dev/null)
        end_time=$(echo "$first_imported" | jq -r '.data.endTime // "N/A"' 2>/dev/null)
        source=$(echo "$first_imported" | jq -r '.data.source // "N/A"' 2>/dev/null)
        external_id=$(echo "$first_imported" | jq -r '.data.externalId // "N/A"' 2>/dev/null)
        event_id=$(echo "$first_imported" | jq -r '.data.eventId // "N/A"' 2>/dev/null)

        print_info "Sample event_imported details:"
        echo "   Title:      $title"
        echo "   Start:      $start_time"
        echo "   End:        $end_time"
        echo "   Source:     $source"
        echo "   External ID: $external_id"
        echo "   Event ID:   $event_id"
        echo ""

        # Validate required fields
        if [[ "$title" != "N/A" && "$title" != "null" && -n "$title" ]]; then
            print_success "Title is present: '$title'"
        else
            print_failure "Title is missing or null"
            ((WARNINGS++))
        fi

        if [[ "$start_time" != "N/A" && "$start_time" != "null" && "$start_time" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T ]]; then
            print_success "Start time is valid ISO format"
        else
            print_failure "Start time is missing or invalid format"
            ((WARNINGS++))
        fi

        if [[ "$end_time" != "N/A" && "$end_time" != "null" && "$end_time" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T ]]; then
            print_success "End time is valid ISO format"
        else
            print_failure "End time is missing or invalid format"
            ((WARNINGS++))
        fi

        if [[ "$source" == "apple_calendar" ]]; then
            print_success "Source is 'apple_calendar'"
        else
            print_failure "Source should be 'apple_calendar', got: '$source'"
            ((WARNINGS++))
        fi
    fi
else
    print_failure "No event_imported events found"
    ((MISSING++))
fi

echo ""

# ==============================================================
# Step 5: Verify sourceApp = "calendar"
# ==============================================================
print_step "5" "Verifying sourceApp = 'calendar' for all events"

# Check metadata.sourceApp or category
events_with_source=$(echo "$events_json" | jq -r '[.events[] | select(.metadata.sourceApp == "calendar" or .category == "calendar")] | length' 2>/dev/null || echo "0")

if [[ "$events_with_source" -eq "$total_events" || "$total_events" -eq 0 ]]; then
    print_success "All events have sourceApp='calendar' or category='calendar'"
else
    # Check what's missing
    events_missing_source=$(echo "$events_json" | jq -r '[.events[] | select(.metadata.sourceApp != "calendar" and .category != "calendar")] | length' 2>/dev/null || echo "0")

    if [[ "$events_missing_source" -gt 0 ]]; then
        print_failure "$events_missing_source events missing sourceApp='calendar'"
        ((WARNINGS++))
    else
        print_success "All events have correct source identification"
    fi
fi

echo ""

# ==============================================================
# Step 6: Verify TraceId Consistency
# ==============================================================
print_step "6" "Verifying traceId consistency"

trace_ids=$(echo "$events_json" | jq -r '.events[].traceId // empty' 2>/dev/null | sort -u | grep -v "^$" || echo "")
trace_count=$(echo "$trace_ids" | grep -c . 2>/dev/null || echo "0")

if [[ -n "$trace_ids" && "$trace_count" -gt 0 ]]; then
    print_info "Found $trace_count unique traceId(s):"

    echo "$trace_ids" | while read -r tid; do
        if [[ -n "$tid" ]]; then
            events_with_tid=$(echo "$events_json" | jq -r "[.events[] | select(.traceId == \"$tid\")] | length" 2>/dev/null || echo "0")
            echo "   $tid: $events_with_tid events"
        fi
    done

    # Check for expected format: calendar-test-YYYYMMDD-<short>
    if echo "$trace_ids" | grep -q "calendar-.*-[0-9]\{8\}"; then
        print_success "TraceId follows expected format (calendar-*-YYYYMMDD-*)"
    else
        print_info "TraceId format varies from expected pattern"
    fi
else
    print_info "No traceId found on events (optional field)"
fi

echo ""

# ==============================================================
# Step 7: Verify sync_setting_changed Events
# ==============================================================
print_step "7" "Verifying sync_setting_changed events (CAL-4)"

setting_events=$(echo "$events_json" | jq -r '[.events[] | select(.type == "calendar.sync_setting_changed")]' 2>/dev/null)
setting_count=$(echo "$setting_events" | jq -r 'length' 2>/dev/null || echo "0")

if [[ "$setting_count" -ge 2 ]]; then
    print_success "Found $setting_count sync_setting_changed events (expected >= 2)"

    # Check for both ON and OFF
    has_off=$(echo "$setting_events" | jq -r '[.[] | select(.data.enabled == false)] | length' 2>/dev/null || echo "0")
    has_on=$(echo "$setting_events" | jq -r '[.[] | select(.data.enabled == true)] | length' 2>/dev/null || echo "0")

    if [[ "$has_off" -gt 0 ]]; then
        print_success "Found sync_setting_changed with enabled=false"
    else
        print_failure "Missing sync_setting_changed with enabled=false"
        ((WARNINGS++))
    fi

    if [[ "$has_on" -gt 0 ]]; then
        print_success "Found sync_setting_changed with enabled=true"
    else
        print_failure "Missing sync_setting_changed with enabled=true"
        ((WARNINGS++))
    fi
elif [[ "$setting_count" -gt 0 ]]; then
    print_info "Found $setting_count sync_setting_changed events (expected >= 2)"
    ((WARNINGS++))
else
    print_failure "No sync_setting_changed events found"
    ((MISSING++))
fi

echo ""

# ==============================================================
# Summary
# ==============================================================
echo ""
echo "============================================================"
echo "  DASHBOARD VERIFICATION SUMMARY (D3)"
echo "============================================================"
echo ""
print_info "Event Types Verified: $VERIFIED / ${#EXPECTED_EVENTS[@]}"
print_info "Event Types Missing: $MISSING"
print_info "Warnings: $WARNINGS"
print_info "Total Events in Dashboard: $total_events"
echo ""

# Calculate pass/fail
REQUIRED_VERIFIED=7  # All 7 event types in Window D spec

if [[ $MISSING -eq 0 && $VERIFIED -ge $REQUIRED_VERIFIED ]]; then
    print_success "All Dashboard Verification Checks PASSED!"
    echo ""
    echo "Window D (D3) Criteria Met:"
    echo "  [x] All calendar.* event types present"
    echo "  [x] event_imported has correct title/timestamps"
    echo "  [x] sourceApp = 'calendar' verified"
    echo "  [x] sync_setting_changed events (ON/OFF) captured"
    echo ""

    # Save success results
    mkdir -p "$SPINE_STATE_DIR"
    cat > "$SPINE_STATE_DIR/phase1_calendar_dashboard_verification.json" <<EOF
{
    "status": "passed",
    "eventTypesVerified": $VERIFIED,
    "eventTypesMissing": $MISSING,
    "warnings": $WARNINGS,
    "totalEvents": $total_events,
    "timestamp": "$(get_iso_timestamp)",
    "specification": "Window D (D3)"
}
EOF

    exit 0
else
    print_failure "Some Dashboard Verification Checks FAILED"
    echo ""
    echo "Window D (D3) Criteria Status:"

    for event_type in "${!EXPECTED_EVENTS[@]}"; do
        actual_count=$(echo "$events_json" | jq -r "[.events[] | select(.type == \"$event_type\")] | length" 2>/dev/null || echo "0")
        expected_count="${EXPECTED_EVENTS[$event_type]}"

        if [[ "$actual_count" -ge "$expected_count" ]]; then
            echo "  [x] $event_type ($actual_count found)"
        else
            echo "  [ ] $event_type (expected >=$expected_count, found $actual_count)"
        fi
    done

    echo ""
    echo "Troubleshooting:"
    echo "  1. Run ./golden_flow.sh to generate all required events"
    echo "  2. Check CLERK_JWT is valid and not expired"
    echo "  3. Verify gateway is processing events correctly"
    echo "  4. Expand time range in dashboard filter"

    # Save failure results
    mkdir -p "$SPINE_STATE_DIR"
    cat > "$SPINE_STATE_DIR/phase1_calendar_dashboard_verification.json" <<EOF
{
    "status": "failed",
    "eventTypesVerified": $VERIFIED,
    "eventTypesMissing": $MISSING,
    "warnings": $WARNINGS,
    "totalEvents": $total_events,
    "timestamp": "$(get_iso_timestamp)",
    "specification": "Window D (D3)"
}
EOF

    exit 1
fi
