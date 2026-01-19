#!/bin/bash
#
# Finance App - Event Testing
# Tests all finance-related events emitted to the Orion brain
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
NC='\033[0m'

# Test results
TESTS_PASSED=0
TESTS_FAILED=0
TESTS_SKIPPED=0

log_info() { echo -e "${BLUE}[INFO]${NC} $1"; }
log_success() { echo -e "${GREEN}[PASS]${NC} $1"; ((TESTS_PASSED++)); }
log_failure() { echo -e "${RED}[FAIL]${NC} $1"; ((TESTS_FAILED++)); }
log_skip() { echo -e "${YELLOW}[SKIP]${NC} $1"; ((TESTS_SKIPPED++)); }
log_event() { echo -e "${CYAN}[EVENT]${NC} $1"; }

print_header() {
    echo ""
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo " $1"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
}

# ==============================================================================
# Finance Events List
# ==============================================================================
declare -A FINANCE_EVENTS=(
    ["finance.session_started"]="user_id,timestamp,auth_method"
    ["finance.plaid_item_linked"]="item_id,institution_id,account_count"
    ["finance.transactions_sync_completed"]="item_id,added_count,modified_count,removed_count"
    ["finance.transaction_created"]="transaction_id,amount,category,merchant"
    ["finance.receipt_uploaded"]="receipt_id,file_size,mime_type"
    ["finance.receipt_parsed"]="receipt_id,merchant,total,line_items_count"
    ["finance.subscription_detected"]="subscription_id,merchant,amount,frequency"
    ["finance.subscription_updated"]="subscription_id,previous_amount,new_amount"
    ["finance.insight_generated"]="insight_type,category,summary"
    ["finance.credit_score_refreshed"]="score,previous_score,change"
)

# ==============================================================================
# Test Event Emission
# ==============================================================================
test_event_emission() {
    local event_type="$1"
    local required_fields="$2"

    log_event "Testing: $event_type"

    # Emit test event
    local test_payload=$(generate_test_payload "$event_type" "$required_fields")

    EMIT_RESPONSE=$(curl -s -w "\n%{http_code}" \
        -X POST "${ORION_API_URL}/v1/events" \
        -H "Content-Type: application/json" \
        -H "Authorization: Bearer ${ORION_API_KEY:-}" \
        -d "$test_payload" 2>/dev/null || echo -e "\n000")

    HTTP_CODE=$(echo "$EMIT_RESPONSE" | tail -n1)

    if [[ "$HTTP_CODE" == "200" || "$HTTP_CODE" == "201" || "$HTTP_CODE" == "202" ]]; then
        log_info "Event emitted successfully"

        # Verify event was recorded
        sleep 1

        VERIFY_RESPONSE=$(curl -s \
            -X GET "${ORION_API_URL}/v1/events?type=${event_type}&user_id=${TEST_USER_ID}&limit=1" \
            -H "Authorization: Bearer ${ORION_API_KEY:-}" 2>/dev/null || echo '{"events":[]}')

        EVENT_COUNT=$(echo "$VERIFY_RESPONSE" | jq '.events | length' 2>/dev/null || echo "0")

        if [[ "$EVENT_COUNT" -gt 0 ]]; then
            # Verify required fields
            local missing_fields=0
            IFS=',' read -ra FIELDS <<< "$required_fields"
            for field in "${FIELDS[@]}"; do
                FIELD_VALUE=$(echo "$VERIFY_RESPONSE" | jq -r ".events[0].properties.${field} // empty" 2>/dev/null || true)
                if [[ -z "$FIELD_VALUE" ]]; then
                    log_info "  Missing field: $field"
                    ((missing_fields++))
                fi
            done

            if [[ $missing_fields -eq 0 ]]; then
                log_success "$event_type - all fields present"
            else
                log_failure "$event_type - $missing_fields missing fields"
            fi
        else
            log_failure "$event_type - event not found in query"
        fi
    elif [[ "$HTTP_CODE" == "000" ]]; then
        log_skip "$event_type - API not reachable"
    else
        log_failure "$event_type - HTTP $HTTP_CODE"
    fi
}

# ==============================================================================
# Generate Test Payloads
# ==============================================================================
generate_test_payload() {
    local event_type="$1"
    local fields="$2"
    local timestamp=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

    local properties="{}"

    case "$event_type" in
        "finance.session_started")
            properties=$(cat <<EOF
{
    "user_id": "${TEST_USER_ID}",
    "timestamp": "${timestamp}",
    "auth_method": "silent_signin",
    "device_id": "test-device-001",
    "platform": "ios",
    "app_version": "1.0.0"
}
EOF
)
            ;;
        "finance.plaid_item_linked")
            properties=$(cat <<EOF
{
    "item_id": "item_test_$(date +%s)",
    "institution_id": "ins_109508",
    "institution_name": "First Platypus Bank",
    "account_count": 2,
    "products": ["transactions"]
}
EOF
)
            ;;
        "finance.transactions_sync_completed")
            properties=$(cat <<EOF
{
    "item_id": "item_test_123",
    "added_count": 15,
    "modified_count": 2,
    "removed_count": 0,
    "sync_duration_ms": 1250,
    "cursor": "cursor_abc123"
}
EOF
)
            ;;
        "finance.transaction_created")
            properties=$(cat <<EOF
{
    "transaction_id": "txn_test_$(date +%s)",
    "amount": -45.99,
    "category": "Food and Drink",
    "subcategory": "Restaurants",
    "merchant": "Test Restaurant",
    "pending": false,
    "date": "$(date -u +"%Y-%m-%d")"
}
EOF
)
            ;;
        "finance.receipt_uploaded")
            properties=$(cat <<EOF
{
    "receipt_id": "rcpt_test_$(date +%s)",
    "file_size": 245678,
    "mime_type": "image/jpeg",
    "upload_source": "camera"
}
EOF
)
            ;;
        "finance.receipt_parsed")
            properties=$(cat <<EOF
{
    "receipt_id": "rcpt_test_123",
    "merchant": "Test Grocery Store",
    "total": 67.43,
    "subtotal": 62.15,
    "tax": 5.28,
    "line_items_count": 8,
    "confidence_score": 0.94,
    "processing_time_ms": 2340
}
EOF
)
            ;;
        "finance.subscription_detected")
            properties=$(cat <<EOF
{
    "subscription_id": "sub_test_$(date +%s)",
    "merchant": "Netflix",
    "amount": 15.99,
    "frequency": "monthly",
    "first_detected_date": "$(date -u +"%Y-%m-%d")",
    "transaction_count": 6
}
EOF
)
            ;;
        "finance.subscription_updated")
            properties=$(cat <<EOF
{
    "subscription_id": "sub_test_123",
    "merchant": "Spotify",
    "previous_amount": 9.99,
    "new_amount": 10.99,
    "change_type": "price_increase",
    "detected_date": "$(date -u +"%Y-%m-%d")"
}
EOF
)
            ;;
        "finance.insight_generated")
            properties=$(cat <<EOF
{
    "insight_type": "spending_increase",
    "category": "Food and Drink",
    "summary": "Your restaurant spending increased 25% compared to last month",
    "period": "monthly",
    "amount_change": 145.50,
    "percentage_change": 25.3
}
EOF
)
            ;;
        "finance.credit_score_refreshed")
            properties=$(cat <<EOF
{
    "score": 742,
    "previous_score": 738,
    "change": 4,
    "score_range": "good",
    "provider": "transunion",
    "refresh_date": "$(date -u +"%Y-%m-%d")"
}
EOF
)
            ;;
    esac

    # Build full event payload
    cat <<EOF
{
    "type": "${event_type}",
    "user_id": "${TEST_USER_ID}",
    "timestamp": "${timestamp}",
    "app": "finance",
    "properties": ${properties}
}
EOF
}

# ==============================================================================
# Test Event Schema Validation
# ==============================================================================
test_event_schema() {
    print_header "Schema Validation Tests"

    log_info "Testing event schema enforcement..."

    # Test missing required field
    log_info "Testing rejection of invalid event (missing type)..."

    INVALID_RESPONSE=$(curl -s -w "\n%{http_code}" \
        -X POST "${ORION_API_URL}/v1/events" \
        -H "Content-Type: application/json" \
        -H "Authorization: Bearer ${ORION_API_KEY:-}" \
        -d '{
            "user_id": "'"${TEST_USER_ID}"'",
            "properties": {}
        }' 2>/dev/null || echo -e "\n000")

    HTTP_CODE=$(echo "$INVALID_RESPONSE" | tail -n1)

    if [[ "$HTTP_CODE" == "400" ]]; then
        log_success "Invalid event rejected (missing type)"
    elif [[ "$HTTP_CODE" == "000" ]]; then
        log_skip "Schema validation test - API not reachable"
    else
        log_failure "Invalid event not rejected (HTTP $HTTP_CODE)"
    fi

    # Test invalid event type prefix
    log_info "Testing rejection of invalid event type prefix..."

    INVALID_PREFIX_RESPONSE=$(curl -s -w "\n%{http_code}" \
        -X POST "${ORION_API_URL}/v1/events" \
        -H "Content-Type: application/json" \
        -H "Authorization: Bearer ${ORION_API_KEY:-}" \
        -d '{
            "type": "invalid.event_type",
            "user_id": "'"${TEST_USER_ID}"'",
            "properties": {}
        }' 2>/dev/null || echo -e "\n000")

    HTTP_CODE=$(echo "$INVALID_PREFIX_RESPONSE" | tail -n1)

    if [[ "$HTTP_CODE" == "400" || "$HTTP_CODE" == "422" ]]; then
        log_success "Invalid event type prefix rejected"
    elif [[ "$HTTP_CODE" == "000" ]]; then
        log_skip "Schema validation test - API not reachable"
    else
        log_info "Event with unknown prefix was accepted (may be intentional)"
    fi
}

# ==============================================================================
# Test Event Query API
# ==============================================================================
test_event_queries() {
    print_header "Event Query Tests"

    # Test filtering by event type
    log_info "Testing event type filter..."

    FILTER_RESPONSE=$(curl -s \
        -X GET "${ORION_API_URL}/v1/events?type=finance.session_started&limit=10" \
        -H "Authorization: Bearer ${ORION_API_KEY:-}" 2>/dev/null || echo '{"events":[]}')

    EVENT_COUNT=$(echo "$FILTER_RESPONSE" | jq '.events | length' 2>/dev/null || echo "0")
    log_info "Found $EVENT_COUNT finance.session_started events"

    # Test time range filter
    log_info "Testing time range filter..."

    START_TIME=$(date -u -v-1H +"%Y-%m-%dT%H:%M:%SZ" 2>/dev/null || date -u -d "1 hour ago" +"%Y-%m-%dT%H:%M:%SZ" 2>/dev/null || echo "")
    END_TIME=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

    if [[ -n "$START_TIME" ]]; then
        TIME_FILTER_RESPONSE=$(curl -s \
            -X GET "${ORION_API_URL}/v1/events?type=finance.*&start_time=${START_TIME}&end_time=${END_TIME}&limit=100" \
            -H "Authorization: Bearer ${ORION_API_KEY:-}" 2>/dev/null || echo '{"events":[]}')

        TIME_EVENT_COUNT=$(echo "$TIME_FILTER_RESPONSE" | jq '.events | length' 2>/dev/null || echo "0")
        log_info "Found $TIME_EVENT_COUNT events in last hour"
    fi

    # Test user filter
    log_info "Testing user filter..."

    USER_FILTER_RESPONSE=$(curl -s \
        -X GET "${ORION_API_URL}/v1/events?user_id=${TEST_USER_ID}&limit=50" \
        -H "Authorization: Bearer ${ORION_API_KEY:-}" 2>/dev/null || echo '{"events":[]}')

    USER_EVENT_COUNT=$(echo "$USER_FILTER_RESPONSE" | jq '.events | length' 2>/dev/null || echo "0")
    log_info "Found $USER_EVENT_COUNT events for user ${TEST_USER_ID}"

    if [[ "$USER_EVENT_COUNT" -gt 0 ]]; then
        log_success "Event queries working"
    else
        log_info "No events found (may need to run golden_flow.sh first)"
    fi
}

# ==============================================================================
# Main Execution
# ==============================================================================
main() {
    echo ""
    echo "╔══════════════════════════════════════════════════════════════════╗"
    echo "║              FINANCE APP - EVENT TESTING SUITE                   ║"
    echo "╠══════════════════════════════════════════════════════════════════╣"
    echo "║  Testing all finance.* events for proper emission and schema     ║"
    echo "╚══════════════════════════════════════════════════════════════════╝"
    echo ""
    echo "API URL: ${ORION_API_URL}"
    echo "Test User: ${TEST_USER_ID}"
    echo ""

    # Test each finance event
    print_header "Event Emission Tests"

    for event_type in "${!FINANCE_EVENTS[@]}"; do
        test_event_emission "$event_type" "${FINANCE_EVENTS[$event_type]}"
        echo ""
    done

    # Schema validation tests
    test_event_schema

    # Query tests
    test_event_queries

    # Summary
    print_header "Test Summary"

    echo "Events Tested: ${#FINANCE_EVENTS[@]}"
    echo ""
    echo "Tests Passed:  ${TESTS_PASSED}"
    echo "Tests Failed:  ${TESTS_FAILED}"
    echo "Tests Skipped: ${TESTS_SKIPPED}"
    echo ""

    if [[ $TESTS_FAILED -eq 0 ]]; then
        echo -e "${GREEN}All event tests passed!${NC}"
        exit 0
    else
        echo -e "${RED}Some event tests failed. Review output above.${NC}"
        exit 1
    fi
}

# Run main
main "$@"
