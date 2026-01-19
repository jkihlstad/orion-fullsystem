#!/bin/bash
#
# Phase 2: Dashboard Recall Verification
# Queries events for each app and generates a summary report
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/http.sh"
load_env

echo ""
echo "============================================================"
echo "  PHASE 2: DASHBOARD RECALL VERIFICATION"
echo "============================================================"
echo ""
echo "Verifying event recall across all Phase 1 apps..."
echo ""

# Track results
APPS_PASSED=0
APPS_FAILED=0
TOTAL_EVENTS=0

# Define apps and their expected event prefixes
declare -A APP_PREFIXES=(
    ["browser"]="browser"
    ["finance"]="finance"
    ["calendar"]="calendar"
    ["tasks"]="tasks"
    ["email"]="email"
)

# Define minimum expected events per app
declare -A MINIMUM_EVENTS=(
    ["browser"]=1
    ["finance"]=1
    ["calendar"]=1
    ["tasks"]=1
    ["email"]=1
)

# Store results for summary
declare -A APP_COUNTS

# ==============================================================
# Query Events for Each App
# ==============================================================

for app in "${!APP_PREFIXES[@]}"; do
    prefix="${APP_PREFIXES[$app]}"
    min_events="${MINIMUM_EVENTS[$app]}"

    print_step "$app" "Querying ${prefix}.* events"

    # Query events
    if [[ -z "${ADMIN_API_KEY:-}" ]]; then
        response=$(http_get "${PATH_EVENTS_LIST}?category=${prefix}&limit=100" 2>/dev/null || echo '{"events":[]}')
    else
        response=$(http_admin_get "${PATH_ADMIN_RECENT}?category=${prefix}&limit=100" 2>/dev/null || echo '{"events":[]}')
    fi

    status=$(get_status "$response")
    body=$(get_body "$response")

    if [[ "$status" != "200" ]]; then
        print_failure "Failed to query $app events (status: $status)"
        APP_COUNTS["$app"]=0
        ((APPS_FAILED++))
        continue
    fi

    # Count events
    event_count=$(echo "$body" | jq -r '.events | length' 2>/dev/null || echo "0")
    APP_COUNTS["$app"]=$event_count
    ((TOTAL_EVENTS += event_count))

    if [[ "$event_count" -ge "$min_events" ]]; then
        print_success "$app: Found $event_count events (minimum: $min_events)"
        ((APPS_PASSED++))

        # Show event type breakdown
        echo "$body" | jq -r '.events[].type' 2>/dev/null | sort | uniq -c | while read -r count type; do
            echo "    - $type: $count"
        done

        # Show sample traceIds
        trace_ids=$(echo "$body" | jq -r '.events[].traceId // empty' 2>/dev/null | sort -u | head -3)
        if [[ -n "$trace_ids" ]]; then
            print_info "  Sample traceIds:"
            echo "$trace_ids" | while read -r tid; do
                [[ -n "$tid" ]] && echo "    - $tid"
            done
        fi
    else
        print_failure "$app: Found $event_count events (minimum: $min_events)"
        ((APPS_FAILED++))
    fi

    echo ""
done

# ==============================================================
# Cross-App Validation
# ==============================================================
print_step "CROSS-APP" "Validating cross-app consistency"

# Check for Phase 1 test traceIds
today=$(date +%Y%m%d)
phase1_traces=(
    "browser-test-$today"
    "finance-test-$today"
    "calendar-test-$today"
    "tasks-test-$today"
    "email-test-$today"
)

found_traces=0
for trace in "${phase1_traces[@]}"; do
    # Query for this specific traceId
    if [[ -n "${ADMIN_API_KEY:-}" ]]; then
        response=$(http_admin_get "${PATH_ADMIN_RECENT}?traceId=${trace}&limit=10" 2>/dev/null || echo '{"events":[]}')
    else
        response=$(http_get "${PATH_EVENTS_LIST}?traceId=${trace}&limit=10" 2>/dev/null || echo '{"events":[]}')
    fi

    body=$(get_body "$response")
    count=$(echo "$body" | jq -r '.events | length' 2>/dev/null || echo "0")

    if [[ "$count" -gt 0 ]]; then
        print_info "  TraceId $trace: $count events"
        ((found_traces++))
    fi
done

if [[ $found_traces -gt 0 ]]; then
    print_success "Found $found_traces Phase 1 test traces from today"
else
    print_info "No Phase 1 test traces found for today ($today)"
    print_info "This may be expected if tests ran on a different day"
fi

# ==============================================================
# Generate Summary Report
# ==============================================================
echo ""
echo "============================================================"
echo "  PHASE 2 VERIFICATION SUMMARY"
echo "============================================================"
echo ""
print_info "Apps Verified: $APPS_PASSED / ${#APP_PREFIXES[@]}"
print_info "Apps Failed: $APPS_FAILED"
print_info "Total Events Found: $TOTAL_EVENTS"
echo ""

echo "Event Counts by App:"
for app in "${!APP_COUNTS[@]}"; do
    count="${APP_COUNTS[$app]}"
    min="${MINIMUM_EVENTS[$app]}"
    if [[ "$count" -ge "$min" ]]; then
        echo -e "  ${GREEN}[PASS]${NC} $app: $count events"
    else
        echo -e "  ${RED}[FAIL]${NC} $app: $count events (need >= $min)"
    fi
done
echo ""

# Save results
mkdir -p "$SPINE_STATE_DIR"
cat > "$SPINE_STATE_DIR/phase2_recall_verification.json" <<EOF
{
    "appsPassed": $APPS_PASSED,
    "appsFailed": $APPS_FAILED,
    "totalEvents": $TOTAL_EVENTS,
    "eventCounts": {
        "browser": ${APP_COUNTS["browser"]:-0},
        "finance": ${APP_COUNTS["finance"]:-0},
        "calendar": ${APP_COUNTS["calendar"]:-0},
        "tasks": ${APP_COUNTS["tasks"]:-0},
        "email": ${APP_COUNTS["email"]:-0}
    },
    "timestamp": "$(get_iso_timestamp)"
}
EOF

if [[ $APPS_FAILED -eq 0 ]]; then
    print_success "Phase 2 Dashboard Recall: All apps verified!"
    echo ""
    echo "Pass Criteria Met:"
    echo "  [x] browser.* events present"
    echo "  [x] finance.* events present"
    echo "  [x] calendar.* events present"
    echo "  [x] tasks.* events present"
    echo "  [x] email.* events present"
    exit 0
else
    print_failure "Phase 2 Dashboard Recall: Some apps failed verification"
    echo ""
    echo "Next Steps:"
    echo "  1. Run Phase 1 golden flows for failed apps"
    echo "  2. Check event ingestion logs"
    echo "  3. Verify auth and connectivity"
    exit 1
fi
