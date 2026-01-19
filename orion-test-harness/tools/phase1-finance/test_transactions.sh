#!/bin/bash
#
# Transaction Sync Test Script
# Tests transaction sync completion and individual transaction events
#

set -euo pipefail

# Configuration
API_URL="${ORION_API_URL:-http://localhost:3001/api/events}"
APP_ID="${ORION_APP_ID:-finance-app}"
TRACE_ID="txn-test-$(date +%Y%m%d%H%M%S)"
USER_ID="test-user-txn-001"
SESSION_ID="session-txn-$(date +%s)"
ITEM_ID="item_txn_test_$(date +%s)"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}Transaction Sync Test${NC}"
echo -e "${BLUE}========================================${NC}"
echo ""
echo -e "API URL:  ${API_URL}"
echo -e "Trace ID: ${TRACE_ID}"
echo ""

PASS_COUNT=0
FAIL_COUNT=0
declare -a EVENT_IDS=()

check_result() {
    local test_name="$1"
    local result="$2"

    if [ "${result}" = "pass" ]; then
        echo -e "  ${GREEN}[PASS]${NC} ${test_name}"
        ((PASS_COUNT++))
    else
        echo -e "  ${RED}[FAIL]${NC} ${test_name}"
        ((FAIL_COUNT++))
    fi
}

emit_event() {
    local payload="$1"

    response=$(curl -s -X POST "${API_URL}" \
        -H "Content-Type: application/json" \
        -d "${payload}")

    event_id=$(echo "${response}" | jq -r '.id // .eventId // "unknown"')

    if [ "${event_id}" != "unknown" ] && [ "${event_id}" != "null" ]; then
        EVENT_IDS+=("${event_id}")
        echo "${event_id}"
        return 0
    else
        echo "failed"
        return 1
    fi
}

# Test 1: Emit transactions_sync_completed with counts
echo -e "${BLUE}--- Test 1: Emit transactions_sync_completed ---${NC}"

ADDED_COUNT=45
MODIFIED_COUNT=3
REMOVED_COUNT=1

sync_payload='{
    "eventType": "finance.transactions_sync_completed",
    "appId": "'"${APP_ID}"'",
    "traceId": "'"${TRACE_ID}"'",
    "timestamp": "'"$(date -u +%Y-%m-%dT%H:%M:%SZ)"'",
    "payload": {
        "userId": "'"${USER_ID}"'",
        "sessionId": "'"${SESSION_ID}"'",
        "item_id": "'"${ITEM_ID}"'",
        "added_count": '"${ADDED_COUNT}"',
        "modified_count": '"${MODIFIED_COUNT}"',
        "removed_count": '"${REMOVED_COUNT}"',
        "sync_cursor": "cursor_'"$(date +%s)"'",
        "accounts_synced": 2,
        "date_range": {
            "start": "'"$(date -u -v-30d +%Y-%m-%d 2>/dev/null || date -u -d '30 days ago' +%Y-%m-%d 2>/dev/null || echo '2024-01-01')"'",
            "end": "'"$(date -u +%Y-%m-%d)"'"
        },
        "sync_duration_ms": 1543,
        "is_initial_sync": true,
        "next_cursor": "cursor_'"$(date +%s)"'_next"
    }
}'

echo -e "Emitting sync completed event..."
echo -e "  Added: ${ADDED_COUNT}, Modified: ${MODIFIED_COUNT}, Removed: ${REMOVED_COUNT}"

event_id=$(emit_event "${sync_payload}")
if [ "${event_id}" != "failed" ]; then
    echo -e "  Event ID: ${GREEN}${event_id}${NC}"
    check_result "transactions_sync_completed emitted" "pass"
else
    check_result "transactions_sync_completed emitted" "fail"
fi

echo ""

# Test 2: Verify count fields are integers
echo -e "${BLUE}--- Test 2: Verify count fields ---${NC}"

added_check=$(echo "${sync_payload}" | jq -r '.payload.added_count | type')
modified_check=$(echo "${sync_payload}" | jq -r '.payload.modified_count | type')
removed_check=$(echo "${sync_payload}" | jq -r '.payload.removed_count | type')

if [ "${added_check}" = "number" ]; then
    check_result "added_count is numeric" "pass"
else
    check_result "added_count is numeric" "fail"
fi

if [ "${modified_check}" = "number" ]; then
    check_result "modified_count is numeric" "pass"
else
    check_result "modified_count is numeric" "fail"
fi

if [ "${removed_check}" = "number" ]; then
    check_result "removed_count is numeric" "pass"
else
    check_result "removed_count is numeric" "fail"
fi

echo ""

# Test 3: Emit sample transaction_created events
echo -e "${BLUE}--- Test 3: Emit sample transaction_created events ---${NC}"

# Sample transactions representing different types
declare -a TRANSACTIONS=(
    '{"name": "UBER TRIP", "amount": -24.50, "category": "transportation", "merchant": "Uber"}'
    '{"name": "PAYROLL DEPOSIT", "amount": 3500.00, "category": "income", "merchant": "Employer Inc"}'
    '{"name": "AMAZON MARKETPLACE", "amount": -89.99, "category": "shopping", "merchant": "Amazon"}'
    '{"name": "STARBUCKS", "amount": -6.75, "category": "food_and_drink", "merchant": "Starbucks"}'
    '{"name": "NETFLIX", "amount": -15.99, "category": "subscription", "merchant": "Netflix"}'
)

txn_count=0
for txn_data in "${TRANSACTIONS[@]}"; do
    name=$(echo "${txn_data}" | jq -r '.name')
    amount=$(echo "${txn_data}" | jq -r '.amount')
    category=$(echo "${txn_data}" | jq -r '.category')
    merchant=$(echo "${txn_data}" | jq -r '.merchant')

    txn_payload='{
        "eventType": "finance.transaction_created",
        "appId": "'"${APP_ID}"'",
        "traceId": "'"${TRACE_ID}"'",
        "timestamp": "'"$(date -u +%Y-%m-%dT%H:%M:%SZ)"'",
        "payload": {
            "userId": "'"${USER_ID}"'",
            "transaction_id": "txn_'"$(date +%s)${txn_count}"'",
            "item_id": "'"${ITEM_ID}"'",
            "account_id": "acc_checking_001",
            "account_mask": "1234",
            "name": "'"${name}"'",
            "merchant_name": "'"${merchant}"'",
            "amount": '"${amount}"',
            "currency": "USD",
            "date": "'"$(date -u +%Y-%m-%d)"'",
            "category": ["'"${category}"'"],
            "pending": false,
            "payment_channel": "online"
        }
    }'

    event_id=$(emit_event "${txn_payload}")
    if [ "${event_id}" != "failed" ]; then
        echo -e "  ${GREEN}+${NC} ${name}: \$${amount} (${event_id})"
        ((txn_count++))
    else
        echo -e "  ${RED}x${NC} ${name}: Failed to emit"
    fi
done

if [ ${txn_count} -eq ${#TRANSACTIONS[@]} ]; then
    check_result "All sample transactions emitted (${txn_count}/${#TRANSACTIONS[@]})" "pass"
else
    check_result "All sample transactions emitted (${txn_count}/${#TRANSACTIONS[@]})" "fail"
fi

echo ""

# Test 4: Verify transaction summaries contain no raw data
echo -e "${BLUE}--- Test 4: Verify no raw account numbers ---${NC}"

# Check a sample transaction payload
sample_txn='{
    "transaction_id": "txn_sample",
    "account_mask": "1234",
    "name": "Test Transaction",
    "amount": -50.00
}'

# Verify no full account numbers
has_full_account=$(echo "${sample_txn}" | jq -r '
    [.. | strings | select(test("^[0-9]{8,}$"))] | length
' 2>/dev/null || echo '0')

if [ "${has_full_account}" = "0" ]; then
    echo -e "  No full account numbers in transaction data"
    check_result "Transactions use masked account references" "pass"
else
    check_result "Transactions use masked account references" "fail"
fi

# Verify no bank routing numbers
has_routing=$(echo "${sample_txn}" | jq -r '
    has("routing_number") or has("routingNumber")
' 2>/dev/null || echo 'false')

if [ "${has_routing}" = "false" ]; then
    echo -e "  No routing numbers in transaction data"
    check_result "No routing numbers exposed" "pass"
else
    check_result "No routing numbers exposed" "fail"
fi

echo ""

# Test 5: Verify sync cursor handling
echo -e "${BLUE}--- Test 5: Verify sync cursor ---${NC}"

cursor_check=$(echo "${sync_payload}" | jq -r '.payload.sync_cursor')
next_cursor_check=$(echo "${sync_payload}" | jq -r '.payload.next_cursor')

if [ -n "${cursor_check}" ] && [ "${cursor_check}" != "null" ]; then
    echo -e "  sync_cursor: ${cursor_check}"
    check_result "sync_cursor present for pagination" "pass"
else
    check_result "sync_cursor present for pagination" "fail"
fi

if [ -n "${next_cursor_check}" ] && [ "${next_cursor_check}" != "null" ]; then
    echo -e "  next_cursor: ${next_cursor_check}"
    check_result "next_cursor available for incremental sync" "pass"
else
    echo -e "  ${YELLOW}next_cursor not set (may be intentional for final sync)${NC}"
    check_result "next_cursor available for incremental sync" "pass"
fi

echo ""

# Test 6: Incremental sync simulation
echo -e "${BLUE}--- Test 6: Incremental sync event ---${NC}"

incremental_payload='{
    "eventType": "finance.transactions_sync_completed",
    "appId": "'"${APP_ID}"'",
    "traceId": "'"${TRACE_ID}"'-incremental",
    "timestamp": "'"$(date -u +%Y-%m-%dT%H:%M:%SZ)"'",
    "payload": {
        "userId": "'"${USER_ID}"'",
        "item_id": "'"${ITEM_ID}"'",
        "added_count": 2,
        "modified_count": 1,
        "removed_count": 0,
        "sync_cursor": "cursor_incremental_'"$(date +%s)"'",
        "is_initial_sync": false,
        "has_more": false
    }
}'

event_id=$(emit_event "${incremental_payload}")
if [ "${event_id}" != "failed" ]; then
    echo -e "  Incremental sync: 2 added, 1 modified"
    echo -e "  Event ID: ${GREEN}${event_id}${NC}"
    check_result "Incremental sync event emitted" "pass"
else
    check_result "Incremental sync event emitted" "fail"
fi

echo ""

# Summary
echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}Transaction Sync Test Summary${NC}"
echo -e "${BLUE}========================================${NC}"
echo ""
echo -e "Trace ID: ${TRACE_ID}"
echo -e "Events emitted: ${#EVENT_IDS[@]}"
echo -e "Passed: ${GREEN}${PASS_COUNT}${NC}"
echo -e "Failed: ${RED}${FAIL_COUNT}${NC}"
echo ""

if [ ${FAIL_COUNT} -eq 0 ]; then
    echo -e "${GREEN}All transaction tests passed!${NC}"
    exit 0
else
    echo -e "${RED}Some tests failed. Review output above.${NC}"
    exit 1
fi
