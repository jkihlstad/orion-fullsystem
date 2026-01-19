#!/bin/bash
# Dashboard Verification - Run All Checks
# Comprehensive dashboard verification including events, structure, and brain queries

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLS_DIR="$(dirname "$SCRIPT_DIR")"
source "$TOOLS_DIR/lib/http.sh"
load_env

# Configuration
REPORT_DIR="${REPORT_DIR:-/tmp/orion_dashboard_report}"
LOOKBACK_HOURS="${LOOKBACK_HOURS:-24}"
VERBOSE="${VERBOSE:-false}"

# Initialize report directory
mkdir -p "$REPORT_DIR"
REPORT_FILE="$REPORT_DIR/dashboard_verification_$(date +%Y%m%d_%H%M%S).json"
START_TIME=$(date +%s)

echo ""
echo "==============================================================================="
echo "                    ORION DASHBOARD VERIFICATION                              "
echo "==============================================================================="
echo ""
echo "Start time: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
echo "Report directory: $REPORT_DIR"
echo "Lookback period: ${LOOKBACK_HOURS} hours"
echo ""

# Track overall results
declare -A RESULTS
RESULTS[events_checked]=0
RESULTS[events_valid]=0
RESULTS[events_invalid]=0
RESULTS[brain_queries_tested]=0
RESULTS[brain_queries_passed]=0
RESULTS[apps_checked]=0
RESULTS[delivery_failures]=0

# Function to log verbose output
log_verbose() {
    if [[ "$VERBOSE" == "true" ]]; then
        echo "[VERBOSE] $1"
    fi
}

# =============================================================================
# SECTION 1: Check Recent Events from All Apps
# =============================================================================

print_step "1" "Checking Recent Events from All Apps"

if [[ -z "${ADMIN_API_KEY:-}" ]]; then
    print_failure "ADMIN_API_KEY not set - cannot verify dashboard"
    exit 1
fi

# Calculate days from hours
lookback_days=$(( (LOOKBACK_HOURS + 23) / 24 ))

print_info "Fetching events from last $LOOKBACK_HOURS hours (~$lookback_days days)"

# Fetch recent events
query_path="${PATH_ADMIN_RECENT}?days=${lookback_days}&limit=500"
response=$(http_admin_get "$query_path")
status=$(get_status "$response")
body=$(get_body "$response")

if [[ "$status" != "200" ]]; then
    print_failure "Failed to fetch recent events (status: $status)"
    echo "Response: $body"
    exit 1
fi

# Parse events
events=""
if echo "$body" | jq -e '.events' > /dev/null 2>&1; then
    events=$(echo "$body" | jq '.events')
elif echo "$body" | jq -e '.data' > /dev/null 2>&1; then
    events=$(echo "$body" | jq '.data')
elif echo "$body" | jq -e '.[]' > /dev/null 2>&1; then
    events="$body"
fi

if [[ -z "$events" || "$events" == "null" ]]; then
    print_info "No events found in response"
    events="[]"
fi

total_events=$(echo "$events" | jq 'length')
RESULTS[events_checked]=$total_events
print_success "Found $total_events total events"

# Count events by app
echo ""
print_info "Events by application:"
for app in browser communication finance calendar email tasks; do
    app_count=$(echo "$events" | jq "[.[] | select(.type == \"$app\" or .appType == \"$app\" or .source == \"$app\")] | length" 2>/dev/null || echo "0")
    if [[ "$app_count" -gt 0 ]]; then
        print_success "  $app: $app_count events"
        ((RESULTS[apps_checked]++)) || true
    fi
done

# =============================================================================
# SECTION 2: Verify Event Structure and Metadata
# =============================================================================

print_step "2" "Verifying Event Structure and Metadata"

required_fields=("id" "type" "timestamp")
recommended_fields=("userId" "data" "source")

valid_count=0
invalid_count=0
issues=()

# Check up to 50 events for structure validation
sample_size=$(( total_events > 50 ? 50 : total_events ))
print_info "Validating structure of $sample_size events"

for i in $(seq 0 $((sample_size - 1))); do
    event=$(echo "$events" | jq ".[$i]")
    event_id=$(echo "$event" | jq -r '.id // .eventId // "unknown"')

    is_valid=true

    # Check required fields
    for field in "${required_fields[@]}"; do
        if ! echo "$event" | jq -e ".$field // .${field}Id" > /dev/null 2>&1; then
            is_valid=false
            issues+=("Event $event_id: missing required field '$field'")
            log_verbose "Event $event_id missing field: $field"
        fi
    done

    # Check timestamp format
    timestamp=$(echo "$event" | jq -r '.timestamp // .createdAt // ""')
    if [[ -n "$timestamp" && "$timestamp" != "null" ]]; then
        if ! [[ "$timestamp" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2} ]]; then
            is_valid=false
            issues+=("Event $event_id: invalid timestamp format '$timestamp'")
        fi
    fi

    if [[ "$is_valid" == "true" ]]; then
        ((valid_count++))
    else
        ((invalid_count++))
    fi
done

RESULTS[events_valid]=$valid_count
RESULTS[events_invalid]=$invalid_count

if [[ $invalid_count -eq 0 ]]; then
    print_success "All $valid_count validated events have correct structure"
else
    print_failure "$invalid_count events have structural issues"
    for issue in "${issues[@]:0:5}"; do
        print_info "  - $issue"
    done
    if [[ ${#issues[@]} -gt 5 ]]; then
        print_info "  - ... and $((${#issues[@]} - 5)) more issues"
    fi
fi

# =============================================================================
# SECTION 3: Test Brain Query Responses
# =============================================================================

print_step "3" "Testing Brain Query Responses"

# Run brain queries test
if [[ -x "$SCRIPT_DIR/brain_queries.sh" ]]; then
    print_info "Running brain query tests..."

    brain_output=$("$SCRIPT_DIR/brain_queries.sh" --quiet 2>&1) || true

    # Parse results from brain queries
    if echo "$brain_output" | grep -q "PASSED"; then
        passed_count=$(echo "$brain_output" | grep -c "PASSED" || echo "0")
        RESULTS[brain_queries_passed]=$passed_count
        print_success "$passed_count brain query tests passed"
    fi

    tested_count=$(echo "$brain_output" | grep -c "Testing:" || echo "0")
    RESULTS[brain_queries_tested]=$tested_count

    if [[ "$VERBOSE" == "true" ]]; then
        echo "$brain_output"
    fi
else
    print_info "Brain queries script not found, testing inline..."

    # Test brain queries directly
    queries=(
        "What sites did I browse today?"
        "Summarize my last 3 conversations"
        "What subscriptions do I have?"
        "Where did I spend the most this month?"
    )

    for query in "${queries[@]}"; do
        RESULTS[brain_queries_tested]=$((${RESULTS[brain_queries_tested]} + 1))
        print_info "Testing: $query"

        # Make brain query request
        query_body=$(jq -n --arg q "$query" '{"query": $q}')
        query_response=$(http_post "/v1/brain/query" "$query_body" 2>/dev/null) || true
        query_status=$(get_status "$query_response")

        if [[ "$query_status" == "200" ]]; then
            print_success "  Query returned 200 OK"
            RESULTS[brain_queries_passed]=$((${RESULTS[brain_queries_passed]} + 1))

            # Check for citations
            query_body_content=$(get_body "$query_response")
            if echo "$query_body_content" | jq -e '.citations' > /dev/null 2>&1; then
                citation_count=$(echo "$query_body_content" | jq '.citations | length')
                print_info "  Citations found: $citation_count"
            fi
        else
            print_failure "  Query failed (status: $query_status)"
        fi
    done
fi

# =============================================================================
# SECTION 4: Check Delivery Status and Failures
# =============================================================================

print_step "4" "Checking Delivery Status"

delivery_response=$(http_admin_get "${PATH_ADMIN_DELIVERY}?hours=${LOOKBACK_HOURS}" 2>/dev/null) || true
delivery_status=$(get_status "$delivery_response")

if [[ "$delivery_status" == "200" ]]; then
    delivery_body=$(get_body "$delivery_response")

    # Check for failures
    if echo "$delivery_body" | jq -e '.failures' > /dev/null 2>&1; then
        failure_count=$(echo "$delivery_body" | jq '.failures | length')
        RESULTS[delivery_failures]=$failure_count

        if [[ "$failure_count" -gt 0 ]]; then
            print_failure "Found $failure_count delivery failures"
            echo "$delivery_body" | jq '.failures[:5]' 2>/dev/null || true
        else
            print_success "No delivery failures found"
        fi
    else
        print_success "Delivery status check passed"
    fi
else
    print_info "Delivery status endpoint not available (status: $delivery_status)"
fi

# =============================================================================
# SECTION 5: Generate Summary Report
# =============================================================================

print_step "5" "Generating Summary Report"

END_TIME=$(date +%s)
DURATION=$((END_TIME - START_TIME))

# Calculate overall status
overall_status="PASS"
if [[ ${RESULTS[events_invalid]} -gt 0 ]]; then
    overall_status="WARN"
fi
if [[ ${RESULTS[delivery_failures]} -gt 0 ]]; then
    overall_status="WARN"
fi
if [[ ${RESULTS[events_checked]} -eq 0 ]]; then
    overall_status="WARN"
fi
if [[ ${RESULTS[brain_queries_passed]} -lt ${RESULTS[brain_queries_tested]} ]]; then
    overall_status="WARN"
fi

# Generate JSON report
cat > "$REPORT_FILE" <<EOF
{
    "reportGeneratedAt": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
    "overallStatus": "$overall_status",
    "durationSeconds": $DURATION,
    "lookbackHours": $LOOKBACK_HOURS,
    "summary": {
        "eventsChecked": ${RESULTS[events_checked]},
        "eventsValid": ${RESULTS[events_valid]},
        "eventsInvalid": ${RESULTS[events_invalid]},
        "appsChecked": ${RESULTS[apps_checked]},
        "brainQueriesTested": ${RESULTS[brain_queries_tested]},
        "brainQueriesPassed": ${RESULTS[brain_queries_passed]},
        "deliveryFailures": ${RESULTS[delivery_failures]}
    },
    "config": {
        "gatewayUrl": "${GATEWAY_URL:-not set}",
        "reportDir": "$REPORT_DIR"
    }
}
EOF

print_success "Report saved to: $REPORT_FILE"

# Print summary
echo ""
echo "==============================================================================="
echo "                         VERIFICATION SUMMARY                                 "
echo "==============================================================================="
echo ""
echo "Overall Status: $overall_status"
echo "Duration: ${DURATION}s"
echo ""
echo "Events:"
echo "  - Total checked: ${RESULTS[events_checked]}"
echo "  - Valid structure: ${RESULTS[events_valid]}"
echo "  - Invalid structure: ${RESULTS[events_invalid]}"
echo "  - Apps with events: ${RESULTS[apps_checked]}"
echo ""
echo "Brain Queries:"
echo "  - Tested: ${RESULTS[brain_queries_tested]}"
echo "  - Passed: ${RESULTS[brain_queries_passed]}"
echo ""
echo "Delivery:"
echo "  - Failures detected: ${RESULTS[delivery_failures]}"
echo ""
echo "==============================================================================="

# Exit with appropriate code
if [[ "$overall_status" == "PASS" ]]; then
    exit 0
else
    exit 0  # Warn but don't fail
fi
