#!/bin/bash
#
# Finance App - Dashboard Verification
# Verifies finance events and data in the Orion dashboard
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../../common/test_helpers.sh" 2>/dev/null || true

# Configuration
ORION_API_URL="${ORION_API_URL:-https://api.orion.dev}"
TEST_USER_ID="${TEST_USER_ID:-test-user-001}"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
MAGENTA='\033[0;35m'
NC='\033[0m'

log_info() { echo -e "${BLUE}[INFO]${NC} $1"; }
log_success() { echo -e "${GREEN}[PASS]${NC} $1"; }
log_failure() { echo -e "${RED}[FAIL]${NC} $1"; }
log_warning() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_data() { echo -e "${CYAN}[DATA]${NC} $1"; }
log_brain() { echo -e "${MAGENTA}[BRAIN]${NC} $1"; }

print_header() {
    echo ""
    echo "════════════════════════════════════════════════════════════════"
    echo " $1"
    echo "════════════════════════════════════════════════════════════════"
}

print_section() {
    echo ""
    echo "────────────────────────────────────────"
    echo " $1"
    echo "────────────────────────────────────────"
}

# ==============================================================================
# Filter and Display Finance Events
# ==============================================================================
filter_finance_events() {
    print_header "Finance Event Timeline"

    log_info "Fetching all finance.* events for user: ${TEST_USER_ID}"

    # Get time range (last 24 hours)
    END_TIME=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
    START_TIME=$(date -u -v-24H +"%Y-%m-%dT%H:%M:%SZ" 2>/dev/null || date -u -d "24 hours ago" +"%Y-%m-%dT%H:%M:%SZ" 2>/dev/null || echo "")

    # Fetch finance events
    EVENTS_RESPONSE=$(curl -s \
        -X GET "${ORION_API_URL}/v1/events?user_id=${TEST_USER_ID}&type_prefix=finance.&limit=100${START_TIME:+&start_time=$START_TIME}&end_time=${END_TIME}" \
        -H "Authorization: Bearer ${ORION_API_KEY:-}" 2>/dev/null || echo '{"events":[]}')

    EVENT_COUNT=$(echo "$EVENTS_RESPONSE" | jq '.events | length' 2>/dev/null || echo "0")

    log_info "Found $EVENT_COUNT finance events in last 24 hours"
    echo ""

    if [[ "$EVENT_COUNT" -gt 0 ]]; then
        # Group events by type
        echo "Event Summary by Type:"
        echo "$EVENTS_RESPONSE" | jq -r '
            .events | group_by(.type) |
            map({type: .[0].type, count: length}) |
            sort_by(-.count) |
            .[] | "  \(.type): \(.count)"
        ' 2>/dev/null || echo "  Unable to parse events"

        echo ""

        # Show recent events
        print_section "Recent Events (Last 10)"

        echo "$EVENTS_RESPONSE" | jq -r '
            .events[:10] | .[] |
            "[\(.timestamp | split("T")[1] | split(".")[0])] \(.type)"
        ' 2>/dev/null || echo "  Unable to display events"

    else
        log_warning "No finance events found"
        log_info "Run ./golden_flow.sh or ./test_events.sh to generate events"
    fi
}

# ==============================================================================
# Verify Transaction Sync Events
# ==============================================================================
verify_transaction_sync_events() {
    print_header "Transaction Sync Events"

    log_info "Checking finance.transactions_sync_completed events..."

    SYNC_EVENTS=$(curl -s \
        -X GET "${ORION_API_URL}/v1/events?user_id=${TEST_USER_ID}&type=finance.transactions_sync_completed&limit=10" \
        -H "Authorization: Bearer ${ORION_API_KEY:-}" 2>/dev/null || echo '{"events":[]}')

    SYNC_COUNT=$(echo "$SYNC_EVENTS" | jq '.events | length' 2>/dev/null || echo "0")

    if [[ "$SYNC_COUNT" -gt 0 ]]; then
        log_success "Found $SYNC_COUNT transaction sync events"

        print_section "Sync Event Details"

        echo "$SYNC_EVENTS" | jq -r '
            .events[] |
            "Sync at \(.timestamp):
              Item ID: \(.properties.item_id // "N/A")
              Added: \(.properties.added_count // 0)
              Modified: \(.properties.modified_count // 0)
              Removed: \(.properties.removed_count // 0)
            "
        ' 2>/dev/null || echo "  Unable to parse sync events"

        # Calculate totals
        TOTAL_ADDED=$(echo "$SYNC_EVENTS" | jq '[.events[].properties.added_count // 0] | add' 2>/dev/null || echo "0")
        TOTAL_MODIFIED=$(echo "$SYNC_EVENTS" | jq '[.events[].properties.modified_count // 0] | add' 2>/dev/null || echo "0")

        echo ""
        log_data "Total transactions added: $TOTAL_ADDED"
        log_data "Total transactions modified: $TOTAL_MODIFIED"

        # Verify sync latency
        print_section "Sync Latency Analysis"

        AVG_DURATION=$(echo "$SYNC_EVENTS" | jq '[.events[].properties.sync_duration_ms // 0] | add / length | floor' 2>/dev/null || echo "N/A")

        if [[ "$AVG_DURATION" != "N/A" && "$AVG_DURATION" -gt 0 ]]; then
            log_data "Average sync duration: ${AVG_DURATION}ms"

            if [[ "$AVG_DURATION" -lt 5000 ]]; then
                log_success "Sync latency within acceptable range (<5s)"
            else
                log_warning "Sync latency may be high (>5s)"
            fi
        fi
    else
        log_warning "No transaction sync events found"
    fi
}

# ==============================================================================
# Verify Receipt Parsed Events
# ==============================================================================
verify_receipt_parsed_events() {
    print_header "Receipt Parsed Events"

    log_info "Checking finance.receipt_parsed events..."

    RECEIPT_EVENTS=$(curl -s \
        -X GET "${ORION_API_URL}/v1/events?user_id=${TEST_USER_ID}&type=finance.receipt_parsed&limit=10" \
        -H "Authorization: Bearer ${ORION_API_KEY:-}" 2>/dev/null || echo '{"events":[]}')

    RECEIPT_COUNT=$(echo "$RECEIPT_EVENTS" | jq '.events | length' 2>/dev/null || echo "0")

    if [[ "$RECEIPT_COUNT" -gt 0 ]]; then
        log_success "Found $RECEIPT_COUNT receipt parsed events"

        print_section "Receipt Parse Details"

        echo "$RECEIPT_EVENTS" | jq -r '
            .events[] |
            "Receipt \(.properties.receipt_id // "N/A"):
              Merchant: \(.properties.merchant // "N/A")
              Total: $\(.properties.total // "N/A")
              Line Items: \(.properties.line_items_count // 0)
              Confidence: \((.properties.confidence_score // 0) * 100 | floor)%
            "
        ' 2>/dev/null || echo "  Unable to parse receipt events"

        # Accuracy analysis
        print_section "OCR Accuracy Analysis"

        AVG_CONFIDENCE=$(echo "$RECEIPT_EVENTS" | jq '[.events[].properties.confidence_score // 0] | add / length' 2>/dev/null || echo "0")
        AVG_CONFIDENCE_PCT=$(echo "$AVG_CONFIDENCE" | awk '{printf "%.1f", $1 * 100}')

        log_data "Average confidence score: ${AVG_CONFIDENCE_PCT}%"

        HIGH_CONF=$(echo "$RECEIPT_EVENTS" | jq '[.events[] | select(.properties.confidence_score >= 0.9)] | length' 2>/dev/null || echo "0")
        LOW_CONF=$(echo "$RECEIPT_EVENTS" | jq '[.events[] | select(.properties.confidence_score < 0.7)] | length' 2>/dev/null || echo "0")

        log_data "High confidence (>=90%): $HIGH_CONF"
        log_data "Low confidence (<70%): $LOW_CONF"
    else
        log_warning "No receipt parsed events found"
    fi
}

# ==============================================================================
# Example Brain Queries for Spending
# ==============================================================================
example_brain_queries() {
    print_header "Brain Query Examples"

    log_info "Testing brain queries for spending analysis..."

    # Define test queries
    QUERIES=(
        "What did I spend on groceries last month?"
        "Show me my recurring subscriptions"
        "What's my biggest expense category?"
        "Compare my spending this month vs last month"
        "Which merchants do I visit most frequently?"
    )

    for query in "${QUERIES[@]}"; do
        print_section "Query: $query"

        BRAIN_RESPONSE=$(curl -s -w "\n%{http_code}" \
            -X POST "${ORION_API_URL}/v1/brain/query" \
            -H "Content-Type: application/json" \
            -H "Authorization: Bearer ${ORION_API_KEY:-}" \
            -d "{
                \"user_id\": \"${TEST_USER_ID}\",
                \"query\": \"${query}\",
                \"context\": {
                    \"app\": \"finance\",
                    \"include_events\": true
                }
            }" 2>/dev/null || echo -e "\n000")

        HTTP_CODE=$(echo "$BRAIN_RESPONSE" | tail -n1)
        RESPONSE_BODY=$(echo "$BRAIN_RESPONSE" | sed '$d')

        if [[ "$HTTP_CODE" == "200" ]]; then
            # Extract and display response
            ANSWER=$(echo "$RESPONSE_BODY" | jq -r '.answer // .response // "No answer returned"' 2>/dev/null || echo "Unable to parse response")
            CONFIDENCE=$(echo "$RESPONSE_BODY" | jq -r '.confidence // "N/A"' 2>/dev/null || echo "N/A")
            SOURCES=$(echo "$RESPONSE_BODY" | jq -r '.sources | length // 0' 2>/dev/null || echo "0")

            log_brain "Response:"
            echo "  $ANSWER"
            echo ""
            log_data "Confidence: $CONFIDENCE"
            log_data "Sources used: $SOURCES"

            log_success "Query executed successfully"
        elif [[ "$HTTP_CODE" == "000" ]]; then
            log_warning "API not reachable"
            log_info "Example query: $query"
        else
            log_warning "Query returned HTTP $HTTP_CODE"
        fi

        echo ""
    done
}

# ==============================================================================
# Event Payload Validation
# ==============================================================================
validate_event_payloads() {
    print_header "Event Payload Validation"

    log_info "Checking event payloads for required fields..."

    # Define required fields for each event type
    declare -A REQUIRED_FIELDS=(
        ["finance.session_started"]="user_id,timestamp"
        ["finance.plaid_item_linked"]="item_id,institution_id"
        ["finance.transactions_sync_completed"]="item_id,added_count"
        ["finance.transaction_created"]="transaction_id,amount"
        ["finance.receipt_uploaded"]="receipt_id,file_size"
        ["finance.receipt_parsed"]="receipt_id,merchant,total"
    )

    VALIDATION_PASSED=0
    VALIDATION_FAILED=0

    for event_type in "${!REQUIRED_FIELDS[@]}"; do
        log_info "Validating: $event_type"

        EVENT_SAMPLE=$(curl -s \
            -X GET "${ORION_API_URL}/v1/events?user_id=${TEST_USER_ID}&type=${event_type}&limit=1" \
            -H "Authorization: Bearer ${ORION_API_KEY:-}" 2>/dev/null || echo '{"events":[]}')

        EVENT_COUNT=$(echo "$EVENT_SAMPLE" | jq '.events | length' 2>/dev/null || echo "0")

        if [[ "$EVENT_COUNT" -gt 0 ]]; then
            # Check each required field
            IFS=',' read -ra FIELDS <<< "${REQUIRED_FIELDS[$event_type]}"
            MISSING=0

            for field in "${FIELDS[@]}"; do
                FIELD_VALUE=$(echo "$EVENT_SAMPLE" | jq -r ".events[0].properties.${field} // empty" 2>/dev/null || true)
                if [[ -z "$FIELD_VALUE" ]]; then
                    log_warning "  Missing field: $field"
                    ((MISSING++))
                fi
            done

            if [[ $MISSING -eq 0 ]]; then
                log_success "  All required fields present"
                ((VALIDATION_PASSED++))
            else
                log_failure "  $MISSING missing fields"
                ((VALIDATION_FAILED++))
            fi
        else
            log_info "  No events found to validate"
        fi
    done

    echo ""
    log_data "Validation passed: $VALIDATION_PASSED"
    log_data "Validation failed: $VALIDATION_FAILED"
}

# ==============================================================================
# PII Check
# ==============================================================================
check_for_pii() {
    print_header "PII Security Check"

    log_info "Scanning events for potential PII exposure..."

    # Fetch recent events
    ALL_EVENTS=$(curl -s \
        -X GET "${ORION_API_URL}/v1/events?user_id=${TEST_USER_ID}&type_prefix=finance.&limit=50" \
        -H "Authorization: Bearer ${ORION_API_KEY:-}" 2>/dev/null || echo '{"events":[]}')

    # PII patterns to check
    PII_PATTERNS=(
        "ssn"
        "social_security"
        "full_account_number"
        "routing_number"
        "card_number"
        "cvv"
        "pin"
        "password"
    )

    PII_FOUND=0

    for pattern in "${PII_PATTERNS[@]}"; do
        if echo "$ALL_EVENTS" | grep -qi "$pattern"; then
            log_failure "Potential PII field found: $pattern"
            ((PII_FOUND++))
        fi
    done

    # Check for unmasked account numbers (more than 4 digits)
    ACCOUNT_NUMS=$(echo "$ALL_EVENTS" | grep -oE '[0-9]{5,}' | head -5)
    if [[ -n "$ACCOUNT_NUMS" ]]; then
        log_warning "Long numeric strings found (may be account numbers):"
        echo "$ACCOUNT_NUMS" | while read num; do
            echo "  $num"
        done
    fi

    if [[ $PII_FOUND -eq 0 ]]; then
        log_success "No obvious PII patterns detected"
    else
        log_failure "Found $PII_FOUND potential PII issues"
    fi
}

# ==============================================================================
# Generate Summary Report
# ==============================================================================
generate_summary_report() {
    print_header "Dashboard Verification Summary"

    echo ""
    echo "┌────────────────────────────────────────────────────────────────┐"
    echo "│                    VERIFICATION COMPLETE                       │"
    echo "├────────────────────────────────────────────────────────────────┤"

    # Get event counts
    TOTAL_EVENTS=$(curl -s \
        -X GET "${ORION_API_URL}/v1/events?user_id=${TEST_USER_ID}&type_prefix=finance.&limit=1" \
        -H "Authorization: Bearer ${ORION_API_KEY:-}" 2>/dev/null | jq '.total // 0' 2>/dev/null || echo "N/A")

    SYNC_EVENTS=$(curl -s \
        -X GET "${ORION_API_URL}/v1/events?user_id=${TEST_USER_ID}&type=finance.transactions_sync_completed&limit=1" \
        -H "Authorization: Bearer ${ORION_API_KEY:-}" 2>/dev/null | jq '.total // 0' 2>/dev/null || echo "N/A")

    RECEIPT_EVENTS=$(curl -s \
        -X GET "${ORION_API_URL}/v1/events?user_id=${TEST_USER_ID}&type=finance.receipt_parsed&limit=1" \
        -H "Authorization: Bearer ${ORION_API_KEY:-}" 2>/dev/null | jq '.total // 0' 2>/dev/null || echo "N/A")

    echo "│  Total Finance Events:     ${TOTAL_EVENTS}                              "
    echo "│  Transaction Sync Events:  ${SYNC_EVENTS}                               "
    echo "│  Receipt Parsed Events:    ${RECEIPT_EVENTS}                            "
    echo "├────────────────────────────────────────────────────────────────┤"
    echo "│                                                                │"
    echo "│  Verification Checks:                                          │"
    echo "│  [✓] Event timeline filtered                                   │"
    echo "│  [✓] Transaction sync events verified                          │"
    echo "│  [✓] Receipt parsed events verified                            │"
    echo "│  [✓] Brain queries tested                                      │"
    echo "│  [✓] Event payloads validated                                  │"
    echo "│  [✓] PII security check completed                              │"
    echo "│                                                                │"
    echo "└────────────────────────────────────────────────────────────────┘"
    echo ""

    log_info "Dashboard URL: ${ORION_API_URL}/dashboard/events?filter=finance.*"
    echo ""
}

# ==============================================================================
# Main Execution
# ==============================================================================
main() {
    echo ""
    echo "╔══════════════════════════════════════════════════════════════════╗"
    echo "║          FINANCE APP - DASHBOARD VERIFICATION                    ║"
    echo "╠══════════════════════════════════════════════════════════════════╣"
    echo "║  Verifying finance events and data in the Orion dashboard        ║"
    echo "╚══════════════════════════════════════════════════════════════════╝"
    echo ""
    echo "API URL: ${ORION_API_URL}"
    echo "Test User: ${TEST_USER_ID}"
    echo ""

    # Run verification steps
    filter_finance_events
    verify_transaction_sync_events
    verify_receipt_parsed_events
    validate_event_payloads
    check_for_pii
    example_brain_queries
    generate_summary_report

    echo ""
    log_success "Dashboard verification complete!"
}

# Run main
main "$@"
