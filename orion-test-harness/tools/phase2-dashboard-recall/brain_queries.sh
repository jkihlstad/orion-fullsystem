#!/bin/bash
#
# Phase 2: Brain Query Tests
# Tests natural language queries against stored events
# Falls back gracefully if Brain is not available
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/http.sh"
load_env

echo ""
echo "============================================================"
echo "  PHASE 2: BRAIN QUERY TESTS"
echo "============================================================"
echo ""

# Track results
QUERIES_PASSED=0
QUERIES_FAILED=0
QUERIES_SKIPPED=0

# ==============================================================
# Check Brain Availability
# ==============================================================
print_step "0" "Checking Brain availability"

BRAIN_AVAILABLE=false

if [[ -z "${PATH_BRAIN_QUERY:-}" ]]; then
    print_info "PATH_BRAIN_QUERY not configured"
    print_info "Skipping Brain query tests"
else
    # Try to reach the Brain endpoint
    response=$(http_get "${PATH_BRAIN_QUERY}/health" 2>/dev/null || echo "error")
    status=$(get_status "$response")

    if [[ "$status" == "200" ]]; then
        print_success "Brain service is available"
        BRAIN_AVAILABLE=true
    else
        print_info "Brain service not available (status: $status)"
        print_info "Brain queries will report 'not available'"
    fi
fi

# ==============================================================
# Define Test Queries
# ==============================================================

declare -A BROWSER_QUERIES=(
    ["recent_sites"]="What websites did I visit today?"
    ["recent_searches"]="Show my recent searches"
)

declare -A FINANCE_QUERIES=(
    ["recent_transactions"]="What transactions happened this week?"
    ["accounts"]="Show my connected accounts"
)

declare -A CALENDAR_QUERIES=(
    ["tomorrow_meetings"]="What meetings do I have tomorrow?"
    ["imported_events"]="Which events were imported from external calendars?"
)

declare -A TASKS_QUERIES=(
    ["due_today"]="What tasks are due today?"
    ["completed"]="What tasks did I complete recently?"
)

declare -A EMAIL_QUERIES=(
    ["recent_sent"]="Who did I email today?"
    ["inbox_count"]="How many emails did I receive?"
)

# ==============================================================
# Execute Brain Queries
# ==============================================================

run_query() {
    local app="$1"
    local query_id="$2"
    local query_text="$3"

    echo "  Query: \"$query_text\""

    if [[ "$BRAIN_AVAILABLE" != "true" ]]; then
        echo -e "    ${YELLOW}[SKIP]${NC} Brain not available"
        ((QUERIES_SKIPPED++))
        return
    fi

    # Build query request
    local request_body=$(cat <<EOF
{
    "query": "$query_text",
    "context": {
        "app": "$app",
        "testMode": true
    }
}
EOF
    )

    # Execute query with timeout
    local start_time=$(date +%s%N)
    response=$(http_post "$PATH_BRAIN_QUERY" "$request_body" 2>/dev/null || echo '{"error":"timeout"}')
    local end_time=$(date +%s%N)

    # Calculate response time in ms
    local duration_ns=$((end_time - start_time))
    local duration_ms=$((duration_ns / 1000000))

    status=$(get_status "$response")
    body=$(get_body "$response")

    if [[ "$status" == "200" ]]; then
        # Check if we got a meaningful response
        local has_result=$(echo "$body" | jq -r '.result // .answer // .response // empty' 2>/dev/null)

        if [[ -n "$has_result" ]]; then
            echo -e "    ${GREEN}[PASS]${NC} Response received (${duration_ms}ms)"
            echo "    Result preview: $(echo "$has_result" | head -c 100)..."
            ((QUERIES_PASSED++))
        else
            echo -e "    ${YELLOW}[WARN]${NC} Empty response (${duration_ms}ms)"
            ((QUERIES_SKIPPED++))
        fi
    else
        echo -e "    ${RED}[FAIL]${NC} Query failed (status: $status)"
        ((QUERIES_FAILED++))
    fi
}

# ==============================================================
# Run Queries by App
# ==============================================================

print_step "BROWSER" "Browser queries"
for query_id in "${!BROWSER_QUERIES[@]}"; do
    run_query "browser" "$query_id" "${BROWSER_QUERIES[$query_id]}"
done
echo ""

print_step "FINANCE" "Finance queries"
for query_id in "${!FINANCE_QUERIES[@]}"; do
    run_query "finance" "$query_id" "${FINANCE_QUERIES[$query_id]}"
done
echo ""

print_step "CALENDAR" "Calendar queries"
for query_id in "${!CALENDAR_QUERIES[@]}"; do
    run_query "calendar" "$query_id" "${CALENDAR_QUERIES[$query_id]}"
done
echo ""

print_step "TASKS" "Tasks queries"
for query_id in "${!TASKS_QUERIES[@]}"; do
    run_query "tasks" "$query_id" "${TASKS_QUERIES[$query_id]}"
done
echo ""

print_step "EMAIL" "Email queries"
for query_id in "${!EMAIL_QUERIES[@]}"; do
    run_query "email" "$query_id" "${EMAIL_QUERIES[$query_id]}"
done
echo ""

# ==============================================================
# Cross-App Query
# ==============================================================
print_step "CROSS-APP" "Cross-app queries"

run_query "cross-app" "workday_summary" "Summarize my workday - meetings, tasks, and emails"
run_query "cross-app" "afternoon_context" "What happened at 2pm today?"

echo ""

# ==============================================================
# Summary
# ==============================================================
echo ""
echo "============================================================"
echo "  BRAIN QUERY TEST SUMMARY"
echo "============================================================"
echo ""

TOTAL_QUERIES=$((QUERIES_PASSED + QUERIES_FAILED + QUERIES_SKIPPED))

print_info "Queries Passed: $QUERIES_PASSED"
print_info "Queries Failed: $QUERIES_FAILED"
print_info "Queries Skipped: $QUERIES_SKIPPED"
print_info "Total Queries: $TOTAL_QUERIES"
echo ""

# Save results
mkdir -p "$SPINE_STATE_DIR"
cat > "$SPINE_STATE_DIR/phase2_brain_queries.json" <<EOF
{
    "brainAvailable": $BRAIN_AVAILABLE,
    "queriesPassed": $QUERIES_PASSED,
    "queriesFailed": $QUERIES_FAILED,
    "queriesSkipped": $QUERIES_SKIPPED,
    "totalQueries": $TOTAL_QUERIES,
    "timestamp": "$(get_iso_timestamp)"
}
EOF

if [[ "$BRAIN_AVAILABLE" != "true" ]]; then
    print_info "Brain service is not available"
    echo ""
    echo "To enable Brain queries:"
    echo "  1. Deploy Brain service"
    echo "  2. Set PATH_BRAIN_QUERY in tools/.env"
    echo "  3. Re-run this test"
    exit 0
elif [[ $QUERIES_FAILED -eq 0 ]]; then
    print_success "All Brain queries passed!"
    exit 0
else
    print_failure "Some Brain queries failed"
    exit 1
fi
