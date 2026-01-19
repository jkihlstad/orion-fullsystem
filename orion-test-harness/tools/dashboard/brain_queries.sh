#!/bin/bash
# Dashboard Brain Query Tests
# Test brain query responses and verify citation references

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLS_DIR="$(dirname "$SCRIPT_DIR")"
source "$TOOLS_DIR/lib/http.sh"
load_env

# Configuration
QUIET_MODE=false
TIMEOUT="${BRAIN_QUERY_TIMEOUT:-30}"
RESULTS_FILE="/tmp/orion_brain_query_results.json"

# Parse arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        --quiet|-q)
            QUIET_MODE=true
            shift
            ;;
        --timeout)
            TIMEOUT="$2"
            shift 2
            ;;
        -h|--help)
            cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Test brain query responses and verify citation references.

Options:
  --quiet, -q    Minimal output (for use in scripts)
  --timeout <s>  Query timeout in seconds (default: 30)
  -h, --help     Show this help message

Tests the following queries:
  1. "What sites did I browse today?"
  2. "Summarize my last 3 conversations"
  3. "What subscriptions do I have?"
  4. "Where did I spend the most this month?"
EOF
            exit 0
            ;;
        *)
            echo "Unknown option: $1"
            exit 1
            ;;
    esac
done

# Test queries with expected content hints
declare -a QUERIES=(
    "What sites did I browse today?"
    "Summarize my last 3 conversations"
    "What subscriptions do I have?"
    "Where did I spend the most this month?"
)

declare -a EXPECTED_APPS=(
    "browser"
    "communication"
    "finance"
    "finance"
)

# Track results
total_tests=0
passed_tests=0
failed_tests=0
results_json="[]"

# Print function respecting quiet mode
print_msg() {
    if [[ "$QUIET_MODE" == "false" ]]; then
        echo "$1"
    fi
}

print_header() {
    if [[ "$QUIET_MODE" == "false" ]]; then
        echo ""
        echo "==============================================================================="
        echo "                    BRAIN QUERY VERIFICATION                                  "
        echo "==============================================================================="
        echo ""
    fi
}

print_header

# Check if we have auth
if [[ -z "${CLERK_JWT:-}" ]]; then
    print_msg "Warning: CLERK_JWT not set - brain queries may require authentication"
fi

# Determine brain endpoint
BRAIN_ENDPOINT="${PATH_BRAIN_QUERY:-/v1/brain/query}"

for i in "${!QUERIES[@]}"; do
    query="${QUERIES[$i]}"
    expected_app="${EXPECTED_APPS[$i]}"
    ((total_tests++))

    print_msg "Testing: \"$query\""
    print_msg "  Expected app context: $expected_app"

    # Build request body
    request_body=$(jq -n --arg q "$query" '{"query": $q, "includeContext": true}')

    # Make request
    response=$(timeout "$TIMEOUT" bash -c "http_post '$BRAIN_ENDPOINT' '$request_body'" 2>/dev/null) || {
        print_msg "  [FAILED] Request timed out or failed"
        ((failed_tests++))

        result=$(jq -n \
            --arg q "$query" \
            --arg status "FAILED" \
            --arg reason "timeout" \
            '{query: $q, status: $status, reason: $reason}')
        results_json=$(echo "$results_json" | jq --argjson r "$result" '. + [$r]')
        continue
    }

    status=$(get_status "$response")
    body=$(get_body "$response")

    # Check response status
    if [[ "$status" != "200" ]]; then
        print_msg "  [FAILED] HTTP status: $status"
        ((failed_tests++))

        result=$(jq -n \
            --arg q "$query" \
            --arg status "FAILED" \
            --arg reason "http_$status" \
            '{query: $q, status: $status, reason: $reason}')
        results_json=$(echo "$results_json" | jq --argjson r "$result" '. + [$r]')
        continue
    fi

    # Validate response structure
    if ! echo "$body" | jq -e '.' > /dev/null 2>&1; then
        print_msg "  [FAILED] Invalid JSON response"
        ((failed_tests++))

        result=$(jq -n \
            --arg q "$query" \
            --arg status "FAILED" \
            --arg reason "invalid_json" \
            '{query: $q, status: $status, reason: $reason}')
        results_json=$(echo "$results_json" | jq --argjson r "$result" '. + [$r]')
        continue
    fi

    # Check for response/answer field
    has_response=false
    response_field=""

    if echo "$body" | jq -e '.response' > /dev/null 2>&1; then
        has_response=true
        response_field=$(echo "$body" | jq -r '.response')
    elif echo "$body" | jq -e '.answer' > /dev/null 2>&1; then
        has_response=true
        response_field=$(echo "$body" | jq -r '.answer')
    elif echo "$body" | jq -e '.result' > /dev/null 2>&1; then
        has_response=true
        response_field=$(echo "$body" | jq -r '.result')
    fi

    if [[ "$has_response" == "false" ]]; then
        print_msg "  [FAILED] No response/answer field in response"
        ((failed_tests++))

        result=$(jq -n \
            --arg q "$query" \
            --arg status "FAILED" \
            --arg reason "no_response_field" \
            '{query: $q, status: $status, reason: $reason}')
        results_json=$(echo "$results_json" | jq --argjson r "$result" '. + [$r]')
        continue
    fi

    # Check for citations
    citation_count=0
    has_event_refs=false

    if echo "$body" | jq -e '.citations' > /dev/null 2>&1; then
        citation_count=$(echo "$body" | jq '.citations | length')

        # Check if citations include event references
        if echo "$body" | jq -e '.citations[] | .eventId // .id' > /dev/null 2>&1; then
            has_event_refs=true
        fi
    elif echo "$body" | jq -e '.sources' > /dev/null 2>&1; then
        citation_count=$(echo "$body" | jq '.sources | length')

        if echo "$body" | jq -e '.sources[] | .eventId // .id' > /dev/null 2>&1; then
            has_event_refs=true
        fi
    elif echo "$body" | jq -e '.context' > /dev/null 2>&1; then
        citation_count=$(echo "$body" | jq '.context | length')

        if echo "$body" | jq -e '.context[] | .eventId // .id' > /dev/null 2>&1; then
            has_event_refs=true
        fi
    fi

    # Evaluate result
    passed=true
    warnings=()

    if [[ -z "$response_field" ]]; then
        passed=false
        warnings+=("empty response")
    fi

    if [[ "$citation_count" -eq 0 ]]; then
        warnings+=("no citations")
    fi

    if [[ "$has_event_refs" == "false" && "$citation_count" -gt 0 ]]; then
        warnings+=("citations missing event references")
    fi

    # Response length check
    response_length=${#response_field}
    if [[ "$response_length" -lt 10 ]]; then
        warnings+=("response too short ($response_length chars)")
    fi

    if [[ "$passed" == "true" ]]; then
        ((passed_tests++))
        print_msg "  [PASSED] Response received (${response_length} chars, ${citation_count} citations)"

        if [[ "$has_event_refs" == "true" ]]; then
            print_msg "  [PASSED] Citations include event references"
        fi

        for warning in "${warnings[@]}"; do
            print_msg "  [WARN] $warning"
        done

        result=$(jq -n \
            --arg q "$query" \
            --arg status "PASSED" \
            --argjson citations "$citation_count" \
            --argjson has_refs "$has_event_refs" \
            --argjson length "$response_length" \
            '{query: $q, status: $status, citations: $citations, hasEventRefs: $has_refs, responseLength: $length}')
    else
        ((failed_tests++))
        print_msg "  [FAILED] ${warnings[*]}"

        result=$(jq -n \
            --arg q "$query" \
            --arg status "FAILED" \
            --arg reason "${warnings[*]}" \
            '{query: $q, status: $status, reason: $reason}')
    fi

    results_json=$(echo "$results_json" | jq --argjson r "$result" '. + [$r]')
    print_msg ""
done

# Generate summary
summary=$(jq -n \
    --argjson total "$total_tests" \
    --argjson passed "$passed_tests" \
    --argjson failed "$failed_tests" \
    --argjson results "$results_json" \
    '{
        summary: {
            total: $total,
            passed: $passed,
            failed: $failed,
            passRate: (if $total > 0 then ($passed / $total * 100 | floor) else 0 end)
        },
        results: $results,
        timestamp: now | strftime("%Y-%m-%dT%H:%M:%SZ")
    }')

# Save results
echo "$summary" > "$RESULTS_FILE"

# Print summary
if [[ "$QUIET_MODE" == "false" ]]; then
    echo "==============================================================================="
    echo "                           TEST SUMMARY                                       "
    echo "==============================================================================="
    echo ""
    echo "Total tests: $total_tests"
    echo "Passed: $passed_tests"
    echo "Failed: $failed_tests"
    echo "Pass rate: $(( passed_tests * 100 / total_tests ))%"
    echo ""
    echo "Results saved to: $RESULTS_FILE"
    echo ""
else
    # Quiet mode output for parsing
    echo "Testing: ${#QUERIES[@]} queries"
    echo "PASSED: $passed_tests"
    echo "FAILED: $failed_tests"
fi

# Exit with failure if any tests failed
if [[ "$failed_tests" -gt 0 ]]; then
    exit 1
fi

exit 0
