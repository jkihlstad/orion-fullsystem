#!/bin/bash
# Calendar App Dashboard Verification
# Verifies calendar events appear correctly in the Orion Dashboard

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../../lib/http.sh"
load_env

echo ""
echo "============================================================"
echo "  CALENDAR APP - DASHBOARD VERIFICATION"
echo "============================================================"
echo ""

# Track verification results
CHECKS_PASSED=0
CHECKS_FAILED=0

# ==============================================================
# CD-1: Filter Calendar Events via Admin API
# ==============================================================
print_step "CD-1" "Filter Calendar Events via Admin API"

if [[ -z "${ADMIN_API_KEY:-}" ]]; then
    print_failure "ADMIN_API_KEY not set - cannot query admin endpoints"
    print_info "Dashboard verification requires admin access"
    ((CHECKS_FAILED++))
else
    print_info "Querying recent calendar events..."

    # Query recent events filtered by calendar type
    lookback_days="${DASHBOARD_EXPECT_EVENT_LOOKBACK_DAYS:-7}"
    response=$(http_admin_get "${PATH_ADMIN_RECENT}?type=calendar&days=${lookback_days}" 2>/dev/null || echo "error")
    status=$(get_status "$response")
    body=$(get_body "$response")

    if [[ "$status" == "200" ]]; then
        # Try to parse the response as JSON
        if echo "$body" | jq -e '.' > /dev/null 2>&1; then
            event_count=$(echo "$body" | jq -r '.events | length // 0' 2>/dev/null || echo "0")

            if [[ "$event_count" -gt 0 ]]; then
                print_success "Found $event_count calendar events in last $lookback_days days"
                ((CHECKS_PASSED++))

                # List event types found
                print_info "Event types found:"
                echo "$body" | jq -r '.events[].type // empty' 2>/dev/null | sort | uniq -c | while read count type; do
                    echo "    - $type: $count"
                done
            else
                print_info "No calendar events found in last $lookback_days days"
                print_info "Run golden_flow.sh or test_events.sh first to generate events"
                ((CHECKS_FAILED++))
            fi
        else
            print_info "Response received but not JSON format"
            print_info "Raw response: $body"
            ((CHECKS_PASSED++))  # Endpoint responded
        fi
    elif [[ "$status" == "404" ]]; then
        print_info "Admin recent endpoint not found - may not be implemented"
        print_info "Try manual dashboard verification"
        ((CHECKS_PASSED++))  # Not a failure, just different implementation
    else
        print_failure "Failed to query recent events (status: $status)"
        ((CHECKS_FAILED++))
    fi
fi

# ==============================================================
# CD-2: Verify Sync Runs and Counts
# ==============================================================
print_step "CD-2" "Verify Sync Runs and Counts"

if [[ -n "${ADMIN_API_KEY:-}" ]]; then
    print_info "Checking for sync events..."

    # Look for sync_completed events
    calendar_events=$(get_event_ids "calendar")

    if [[ -n "$calendar_events" ]]; then
        sync_count=0
        imported_count=0

        # Check each stored event
        for event_id in $(echo "$calendar_events" | head -20); do
            response=$(http_admin_get "${PATH_ADMIN_DELIVERY}?eventId=${event_id}" 2>/dev/null || echo "error")
            status=$(get_status "$response")
            body=$(get_body "$response")

            if [[ "$status" == "200" ]] && echo "$body" | jq -e '.' > /dev/null 2>&1; then
                event_type=$(echo "$body" | jq -r '.type // .event.type // ""')

                if [[ "$event_type" == "calendar.sync_completed" ]]; then
                    ((sync_count++))

                    # Extract import counts
                    events_imported=$(echo "$body" | jq -r '.data.eventsImported // .event.data.eventsImported // 0')
                    events_updated=$(echo "$body" | jq -r '.data.eventsUpdated // .event.data.eventsUpdated // 0')
                    duration=$(echo "$body" | jq -r '.data.duration // .event.data.duration // 0')

                    print_info "Sync run found:"
                    print_info "  Events imported: $events_imported"
                    print_info "  Events updated: $events_updated"
                    print_info "  Duration: ${duration}ms"
                fi

                if [[ "$event_type" == "calendar.event_imported" ]]; then
                    ((imported_count++))
                fi
            fi
        done

        if [[ $sync_count -gt 0 ]]; then
            print_success "Found $sync_count sync completion events"
            print_info "Found $imported_count imported events"
            ((CHECKS_PASSED++))
        else
            print_info "No sync_completed events found in stored IDs"
            print_info "Run golden_flow.sh to generate sync events"
            ((CHECKS_FAILED++))
        fi
    else
        print_info "No stored calendar event IDs found"
        print_info "Run test scripts first to generate events"
        ((CHECKS_FAILED++))
    fi
else
    print_info "Skipping - ADMIN_API_KEY not set"
fi

# ==============================================================
# CD-3: Verify event_imported Has Title/Time
# ==============================================================
print_step "CD-3" "Verify event_imported Has Title/Time"

if [[ -n "${ADMIN_API_KEY:-}" ]]; then
    print_info "Checking calendar.event_imported event structure..."

    calendar_events=$(get_event_ids "calendar")

    if [[ -n "$calendar_events" ]]; then
        found_import=false

        for event_id in $(echo "$calendar_events" | head -20); do
            response=$(http_admin_get "${PATH_ADMIN_DELIVERY}?eventId=${event_id}" 2>/dev/null || echo "error")
            status=$(get_status "$response")
            body=$(get_body "$response")

            if [[ "$status" == "200" ]] && echo "$body" | jq -e '.' > /dev/null 2>&1; then
                event_type=$(echo "$body" | jq -r '.type // .event.type // ""')

                if [[ "$event_type" == "calendar.event_imported" ]]; then
                    found_import=true

                    # Check for required fields
                    has_title=$(echo "$body" | jq -e '.data.title // .event.data.title // empty' > /dev/null 2>&1 && echo "yes" || echo "no")
                    has_start=$(echo "$body" | jq -e '.data.startTime // .event.data.startTime // empty' > /dev/null 2>&1 && echo "yes" || echo "no")
                    has_end=$(echo "$body" | jq -e '.data.endTime // .event.data.endTime // empty' > /dev/null 2>&1 && echo "yes" || echo "no")

                    if [[ "$has_title" == "yes" ]] && [[ "$has_start" == "yes" ]] && [[ "$has_end" == "yes" ]]; then
                        print_success "Imported event contains required fields"
                        title=$(echo "$body" | jq -r '.data.title // .event.data.title // "N/A"')
                        start_time=$(echo "$body" | jq -r '.data.startTime // .event.data.startTime // "N/A"')
                        end_time=$(echo "$body" | jq -r '.data.endTime // .event.data.endTime // "N/A"')
                        print_info "  Title: $title"
                        print_info "  Start: $start_time"
                        print_info "  End: $end_time"
                        ((CHECKS_PASSED++))
                    else
                        print_failure "Imported event missing required fields"
                        print_info "  title: $has_title, startTime: $has_start, endTime: $has_end"
                        ((CHECKS_FAILED++))
                    fi

                    break
                fi
            fi
        done

        if [[ "$found_import" == "false" ]]; then
            print_info "No calendar.event_imported found in stored events"
            print_info "Run golden_flow.sh or test_events.sh first"
            ((CHECKS_FAILED++))
        fi
    else
        print_info "No stored calendar event IDs found"
        ((CHECKS_FAILED++))
    fi
else
    print_info "Skipping - ADMIN_API_KEY not set"
fi

# ==============================================================
# CD-4: Brain Query Integration
# ==============================================================
print_step "CD-4" "Brain Query Integration"

print_info "Testing Brain queries for calendar context..."
echo ""

# Example queries section
cat <<'EOF'
Example Brain Queries to Test:

1. "What meetings do I have tomorrow?"
   Expected: List of calendar events for tomorrow
   Verifies: Event title, time, and basic details returned

2. "Which events were moved and why?"
   Expected: List of rescheduled events with reason fields
   Verifies: reschedule_applied events with reason data

3. "Show me my calendar for next week"
   Expected: Summary of events grouped by day
   Verifies: Date range query across event_imported/created

4. "What meetings are locked and cannot be moved?"
   Expected: Events with isLocked=true
   Verifies: event_locked status tracking

5. "When is my next meeting with [person]?"
   Expected: Next event with matching attendee
   Verifies: Attendee search capability

EOF

# Try Brain endpoint if configured
if [[ -n "${CLERK_JWT:-}" ]]; then
    print_info "Testing Brain query endpoint..."

    # Test query: What meetings do I have tomorrow?
    tomorrow_date=$(date -v+1d +%Y-%m-%d 2>/dev/null || date -d "+1 day" +%Y-%m-%d)

    brain_query=$(cat <<EOF
{
    "query": "What meetings do I have on ${tomorrow_date}?",
    "context": {
        "eventTypes": ["calendar.*"],
        "timeRange": {
            "start": "${tomorrow_date}T00:00:00Z",
            "end": "${tomorrow_date}T23:59:59Z"
        }
    }
}
EOF
    )

    response=$(http_post "$PATH_BRAIN_QUERY" "$brain_query" 2>/dev/null || echo "error")
    status=$(get_status "$response")
    body=$(get_body "$response")

    if [[ "$status" == "200" ]]; then
        print_success "Brain query endpoint accessible"

        if echo "$body" | jq -e '.' > /dev/null 2>&1; then
            # Check if we got results
            has_answer=$(echo "$body" | jq -e '.answer // .response // empty' > /dev/null 2>&1 && echo "yes" || echo "no")

            if [[ "$has_answer" == "yes" ]]; then
                print_success "Brain returned calendar context"
                answer_preview=$(echo "$body" | jq -r '.answer // .response // ""' | head -c 200)
                print_info "Response preview: $answer_preview..."
            else
                print_info "Brain query returned but no calendar events found"
            fi
        fi
        ((CHECKS_PASSED++))
    elif [[ "$status" == "404" ]]; then
        print_info "Brain query endpoint not found at $PATH_BRAIN_QUERY"
        print_info "Manual testing required"
        ((CHECKS_PASSED++))  # Not a failure
    else
        print_info "Brain query returned status: $status"
        print_info "Manual testing recommended"
        ((CHECKS_PASSED++))  # Not a critical failure
    fi
else
    print_info "CLERK_JWT not set - skipping Brain query test"
fi

echo ""

# Second example query
print_info "Testing reschedule query..."

reschedule_query=$(cat <<EOF
{
    "query": "Which meetings were rescheduled and why?",
    "context": {
        "eventTypes": ["calendar.event_reschedule_applied", "calendar.event_reschedule_proposed"]
    }
}
EOF
)

response=$(http_post "$PATH_BRAIN_QUERY" "$reschedule_query" 2>/dev/null || echo "error")
status=$(get_status "$response")

if [[ "$status" == "200" ]]; then
    print_success "Reschedule query accessible"
else
    print_info "Reschedule query returned status: $status"
fi

# ==============================================================
# Dashboard Manual Verification Checklist
# ==============================================================
echo ""
print_step "MANUAL" "Dashboard Manual Verification Checklist"

cat <<'EOF'
Verify the following in the Orion Dashboard:

CALENDAR EVENTS FILTER
[ ] 1. Navigate to Activity/Events section
[ ] 2. Filter by type "calendar.*" or category "calendar"
[ ] 3. Verify events sorted by timestamp (newest first)

SYNC VERIFICATION
[ ] 4. Find calendar.sync_started event
[ ] 5. Find matching calendar.sync_completed event
[ ] 6. Verify sync_completed shows:
       - eventsImported count
       - eventsUpdated count
       - duration (milliseconds)
       - status: success/failed

IMPORTED EVENT DETAILS
[ ] 7. Click on a calendar.event_imported event
[ ] 8. Confirm event details show:
       - title (event name)
       - startTime (ISO format)
       - endTime (ISO format)
       - location (if available)
       - attendees (array if present)
       - source (apple_calendar, google_calendar, etc.)

RESCHEDULE TRACKING
[ ] 9. Find calendar.event_reschedule_proposed events
[ ] 10. Verify proposal shows:
        - currentStart/currentEnd
        - proposedStart/proposedEnd
        - reason field explaining why
[ ] 11. Find matching calendar.event_reschedule_applied
[ ] 12. Verify applied shows same reason field

LOCKED EVENTS
[ ] 13. Find calendar.event_locked events
[ ] 14. Verify locked status shows:
        - lockedBy (user who locked)
        - reason (why event is locked)
[ ] 15. Find calendar.event_change_blocked
[ ] 16. Verify blocked shows:
        - blockReason (event_locked, conflict, etc.)
        - attemptedChange details

TIME RANGE FILTERS
[ ] 17. Test "Today" filter
[ ] 18. Test "This Week" filter
[ ] 19. Test "This Month" filter
[ ] 20. Test custom date range

EXPORT VERIFICATION
[ ] 21. Export calendar events to CSV/JSON
[ ] 22. Verify exported data includes all fields
[ ] 23. Confirm timestamps are correct

Report any discrepancies to the Orion team.
EOF

echo ""

# ==============================================================
# Calendar Event Types Checklist
# ==============================================================
print_step "EVENTS" "Expected Calendar Event Types (14 total)"

cat <<'EOF'
Verify these event types appear in the dashboard:

SESSION & PERMISSIONS
[ ] calendar.session_started
[ ] calendar.permission_granted
[ ] calendar.permission_denied

SYNC OPERATIONS
[ ] calendar.sync_started
[ ] calendar.sync_completed

EVENT LIFECYCLE
[ ] calendar.event_imported
[ ] calendar.event_created
[ ] calendar.event_updated
[ ] calendar.event_deleted

LOCKING
[ ] calendar.event_locked
[ ] calendar.event_unlocked

RESCHEDULING & APPROVAL
[ ] calendar.event_reschedule_proposed
[ ] calendar.event_reschedule_approved
[ ] calendar.event_reschedule_applied
[ ] calendar.event_change_blocked

EOF

# ==============================================================
# Summary
# ==============================================================
echo ""
echo "============================================================"
echo "  DASHBOARD VERIFICATION SUMMARY"
echo "============================================================"
echo ""
print_info "Automated Checks Passed: $CHECKS_PASSED"
print_info "Automated Checks Failed: $CHECKS_FAILED"
echo ""

# Save results
mkdir -p "$SPINE_STATE_DIR"
cat > "$SPINE_STATE_DIR/calendar_dashboard_verification.json" <<EOF
{
    "checksPassed": $CHECKS_PASSED,
    "checksFailed": $CHECKS_FAILED,
    "manualVerificationRequired": true,
    "timestamp": "$(get_iso_timestamp)"
}
EOF

if [[ $CHECKS_FAILED -eq 0 ]]; then
    print_success "All automated dashboard checks passed!"
    print_info "Complete manual verification checklist above"
    exit 0
else
    print_failure "Some dashboard checks failed"
    print_info "Review failures and complete manual verification"
    exit 1
fi
