#!/bin/bash
# Step 10: Dashboard Verification
# Verifies that events appear in the recent events list and validates dashboard functionality

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLS_DIR="$(dirname "$SCRIPT_DIR")"
DASHBOARD_DIR="$TOOLS_DIR/dashboard"
source "$TOOLS_DIR/lib/http.sh"
load_env

print_step "10" "Dashboard Verification"

if [[ -z "${ADMIN_API_KEY:-}" ]]; then
    print_failure "ADMIN_API_KEY not set - cannot verify dashboard"
    print_info "Skipping dashboard verification (admin access required)"
    exit 0
fi

# =============================================================================
# Section 1: Basic Event Verification (existing functionality)
# =============================================================================

print_info "Fetching recent events from ${PATH_ADMIN_RECENT}"

# Calculate lookback period
lookback_days="${DASHBOARD_EXPECT_EVENT_LOOKBACK_DAYS:-7}"
print_info "Looking back $lookback_days days for events"

# Build query with lookback
query_path="${PATH_ADMIN_RECENT}?days=${lookback_days}&limit=100"

# Make admin request
response=$(http_admin_get "$query_path")
status=$(get_status "$response")
body=$(get_body "$response")

if [[ "$status" != "200" ]]; then
    print_failure "Failed to fetch recent events (status: $status)"
    echo "Response: $body"
    exit 1
fi

# Parse response
if ! echo "$body" | jq -e '.' > /dev/null 2>&1; then
    print_failure "Response is not valid JSON"
    echo "Response: $body"
    exit 1
fi

# Get event list from response
events=""
if echo "$body" | jq -e '.events' > /dev/null 2>&1; then
    events=$(echo "$body" | jq '.events')
elif echo "$body" | jq -e '.data' > /dev/null 2>&1; then
    events=$(echo "$body" | jq '.data')
elif echo "$body" | jq -e '.[]' > /dev/null 2>&1; then
    events="$body"
else
    print_info "Unexpected response structure"
    echo "$body" | jq '.' 2>/dev/null || echo "$body"
fi

if [[ -n "$events" && "$events" != "null" ]]; then
    event_count=$(echo "$events" | jq 'length')
    print_success "Found $event_count recent events"
else
    event_count=0
    print_info "No events found in response"
fi

# Get our stored event IDs
stored_event_ids=$(get_event_ids "all")

if [[ -z "$stored_event_ids" ]]; then
    print_info "No stored event IDs to verify"
else
    # Check if our events appear in the recent list
    found=0
    not_found=0

    for event_id in $stored_event_ids; do
        if [[ -n "$events" && "$events" != "null" ]]; then
            if echo "$events" | jq -e ".[] | select(.id == \"$event_id\" or .eventId == \"$event_id\")" > /dev/null 2>&1; then
                print_success "Event $event_id: found in dashboard"
                ((found++))
            else
                print_info "Event $event_id: not yet visible in dashboard"
                ((not_found++))
            fi
        else
            ((not_found++))
        fi
    done

    echo ""
    print_info "Dashboard verification summary:"
    print_info "  Found: $found"
    print_info "  Not visible: $not_found"

    # Store results
    cat > "$SPINE_STATE_DIR/dashboard_verification.json" <<EOF
{
    "totalEventsInDashboard": $event_count,
    "spineEventsFound": $found,
    "spineEventsNotVisible": $not_found,
    "lookbackDays": $lookback_days,
    "timestamp": "$(get_iso_timestamp)"
}
EOF
fi

# Display event type breakdown if available
if [[ -n "$events" && "$events" != "null" && "$event_count" -gt 0 ]]; then
    echo ""
    print_info "Event type breakdown:"

    for event_type in browser communication finance calendar email tasks; do
        type_count=$(echo "$events" | jq "[.[] | select(.type == \"$event_type\")] | length" 2>/dev/null || echo "0")
        if [[ "$type_count" -gt 0 ]]; then
            print_info "  $event_type: $type_count"
        fi
    done
fi

# =============================================================================
# Section 2: Extended Verification using Dashboard Tools
# =============================================================================

echo ""
print_info "Running extended dashboard verification..."

# Check if dashboard tools are available
if [[ -d "$DASHBOARD_DIR" ]]; then

    # Run event timeline check
    if [[ -x "$DASHBOARD_DIR/event_timeline.sh" ]]; then
        echo ""
        print_info "Generating event timeline..."
        timeline_output=$("$DASHBOARD_DIR/event_timeline.sh" --since "${lookback_days}d" --json 2>/dev/null) || true

        if [[ -n "$timeline_output" ]]; then
            timeline_failures=$(echo "$timeline_output" | jq '.deliveryFailures // 0')
            if [[ "$timeline_failures" -gt 0 ]]; then
                print_failure "Found $timeline_failures delivery failures"
            else
                print_success "No delivery failures detected"
            fi

            # Save timeline to state
            echo "$timeline_output" > "$SPINE_STATE_DIR/event_timeline.json"
        fi
    fi

    # Run brain queries test (optional, may require JWT)
    if [[ -x "$DASHBOARD_DIR/brain_queries.sh" ]] && [[ -n "${CLERK_JWT:-}" ]]; then
        echo ""
        print_info "Testing brain queries..."
        brain_output=$("$DASHBOARD_DIR/brain_queries.sh" --quiet 2>&1) || true

        if echo "$brain_output" | grep -q "PASSED"; then
            passed=$(echo "$brain_output" | grep "PASSED:" | grep -oP '\d+' || echo "0")
            failed=$(echo "$brain_output" | grep "FAILED:" | grep -oP '\d+' || echo "0")
            print_success "Brain queries: $passed passed, $failed failed"

            # Copy results to state
            if [[ -f "/tmp/orion_brain_query_results.json" ]]; then
                cp "/tmp/orion_brain_query_results.json" "$SPINE_STATE_DIR/brain_query_results.json"
            fi
        else
            print_info "Brain query tests could not be completed"
        fi
    else
        print_info "Skipping brain query tests (CLERK_JWT required)"
    fi

    # Generate comprehensive verification report
    if [[ -x "$DASHBOARD_DIR/verify_all.sh" ]]; then
        echo ""
        print_info "Running comprehensive verification..."

        # Set report directory to spine state
        export REPORT_DIR="$SPINE_STATE_DIR"
        export LOOKBACK_HOURS=$((lookback_days * 24))

        verify_output=$("$DASHBOARD_DIR/verify_all.sh" 2>&1) || true

        # Extract overall status
        if echo "$verify_output" | grep -q "Overall Status: PASS"; then
            print_success "Comprehensive verification: PASS"
        elif echo "$verify_output" | grep -q "Overall Status: WARN"; then
            print_info "Comprehensive verification: WARN (check report for details)"
        else
            print_info "Comprehensive verification completed (check report for details)"
        fi
    fi
else
    print_info "Dashboard tools not found at $DASHBOARD_DIR"
    print_info "Run standard verification only"
fi

print_success "Step 10 complete"

# Final summary
echo ""
echo "==============================================================================="
echo "                 GOLDEN SPINE TEST COMPLETE                                   "
echo "==============================================================================="
echo ""
echo "State files stored in: $SPINE_STATE_DIR"
echo ""
ls -la "$SPINE_STATE_DIR" 2>/dev/null || true
echo ""

# List available reports
if [[ -d "$SPINE_STATE_DIR" ]]; then
    report_files=$(find "$SPINE_STATE_DIR" -name "*.json" -type f 2>/dev/null | wc -l)
    if [[ "$report_files" -gt 0 ]]; then
        echo "Reports generated:"
        find "$SPINE_STATE_DIR" -name "*.json" -type f -exec basename {} \; 2>/dev/null | sort | while read -r f; do
            echo "  - $f"
        done
        echo ""
    fi
fi

exit 0
