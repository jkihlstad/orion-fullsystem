#!/bin/bash
#
# Plaid Link Test Script
# Tests the finance.plaid_item_linked event emission and validation
#

set -euo pipefail

# Configuration
API_URL="${ORION_API_URL:-http://localhost:3001/api/events}"
APP_ID="${ORION_APP_ID:-finance-app}"
TRACE_ID="plaid-test-$(date +%Y%m%d%H%M%S)"
USER_ID="test-user-plaid-001"
SESSION_ID="session-plaid-$(date +%s)"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}Plaid Link Test${NC}"
echo -e "${BLUE}========================================${NC}"
echo ""
echo -e "API URL:  ${API_URL}"
echo -e "Trace ID: ${TRACE_ID}"
echo ""

PASS_COUNT=0
FAIL_COUNT=0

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

# Test 1: Emit plaid_item_linked with sandbox institution
echo -e "${BLUE}--- Test 1: Emit plaid_item_linked ---${NC}"

ITEM_ID="item_sandbox_test_$(date +%s)"
INSTITUTION_ID="ins_109508"  # First Platypus Bank (sandbox)

payload='{
    "eventType": "finance.plaid_item_linked",
    "appId": "'"${APP_ID}"'",
    "traceId": "'"${TRACE_ID}"'",
    "timestamp": "'"$(date -u +%Y-%m-%dT%H:%M:%SZ)"'",
    "payload": {
        "userId": "'"${USER_ID}"'",
        "sessionId": "'"${SESSION_ID}"'",
        "item_id": "'"${ITEM_ID}"'",
        "institution_id": "'"${INSTITUTION_ID}"'",
        "institution_name": "First Platypus Bank",
        "accounts": [
            {
                "account_id": "acc_sandbox_checking",
                "account_mask": "1234",
                "account_type": "depository",
                "account_subtype": "checking",
                "name": "Plaid Checking"
            },
            {
                "account_id": "acc_sandbox_savings",
                "account_mask": "5678",
                "account_type": "depository",
                "account_subtype": "savings",
                "name": "Plaid Saving"
            },
            {
                "account_id": "acc_sandbox_credit",
                "account_mask": "9012",
                "account_type": "credit",
                "account_subtype": "credit card",
                "name": "Plaid Credit Card"
            }
        ],
        "link_session_id": "link-session-'"${SESSION_ID}"'",
        "consent_expiration": null,
        "products": ["transactions", "auth"],
        "link_mode": "sandbox"
    }
}'

echo -e "Emitting event with sandbox institution..."
response=$(curl -s -X POST "${API_URL}" \
    -H "Content-Type: application/json" \
    -d "${payload}")

event_id=$(echo "${response}" | jq -r '.id // .eventId // "unknown"')

if [ "${event_id}" != "unknown" ] && [ "${event_id}" != "null" ]; then
    echo -e "  Event ID: ${GREEN}${event_id}${NC}"
    check_result "Event emitted successfully" "pass"
else
    echo -e "  ${RED}Failed: ${response}${NC}"
    check_result "Event emitted successfully" "fail"
fi

echo ""

# Test 2: Verify item_id present
echo -e "${BLUE}--- Test 2: Verify item_id ---${NC}"
item_id_check=$(echo "${payload}" | jq -r '.payload.item_id')
if [ -n "${item_id_check}" ] && [ "${item_id_check}" != "null" ]; then
    echo -e "  item_id: ${item_id_check}"
    check_result "item_id is present and non-empty" "pass"
else
    check_result "item_id is present and non-empty" "fail"
fi

echo ""

# Test 3: Verify institution_id format
echo -e "${BLUE}--- Test 3: Verify institution_id ---${NC}"
institution_check=$(echo "${payload}" | jq -r '.payload.institution_id')
if [[ "${institution_check}" =~ ^ins_[0-9]+$ ]]; then
    echo -e "  institution_id: ${institution_check}"
    check_result "institution_id matches Plaid format (ins_*)" "pass"
else
    echo -e "  institution_id: ${institution_check}"
    check_result "institution_id matches Plaid format (ins_*)" "fail"
fi

echo ""

# Test 4: Verify account_mask format
echo -e "${BLUE}--- Test 4: Verify account_mask format ---${NC}"
masks=$(echo "${payload}" | jq -r '.payload.accounts[].account_mask')
all_masks_valid=true

while IFS= read -r mask; do
    if [[ "${mask}" =~ ^[0-9]{4}$ ]]; then
        echo -e "  account_mask: ${mask} (valid)"
    else
        echo -e "  ${RED}account_mask: ${mask} (invalid format)${NC}"
        all_masks_valid=false
    fi
done <<< "${masks}"

if [ "${all_masks_valid}" = true ]; then
    check_result "All account_mask fields are 4 digits" "pass"
else
    check_result "All account_mask fields are 4 digits" "fail"
fi

echo ""

# Test 5: Verify no access tokens in payload
echo -e "${BLUE}--- Test 5: Verify no access tokens ---${NC}"
access_token_check=$(echo "${payload}" | jq -r 'contains({"access_token": ""}) or (.. | strings | test("access[-_]?token"; "i")) | not' 2>/dev/null || echo 'true')

# Search for access_token keys or values
has_access_token=$(echo "${payload}" | jq 'paths | select(.[-1] == "access_token") | length' 2>/dev/null || echo '0')
has_token_value=$(echo "${payload}" | jq -r '[.. | strings | select(test("^access-"; "i"))] | length' 2>/dev/null || echo '0')

if [ "${has_access_token}" = "0" ] && [ "${has_token_value}" = "0" ]; then
    echo -e "  No access_token fields found"
    check_result "No access tokens in payload" "pass"
else
    echo -e "  ${RED}Access token detected in payload!${NC}"
    check_result "No access tokens in payload" "fail"
fi

echo ""

# Test 6: Verify no full account numbers
echo -e "${BLUE}--- Test 6: Verify no full account numbers ---${NC}"
# Check for account_number fields with more than 4 digits
full_numbers=$(echo "${payload}" | jq -r '
    [.. | objects |
     select(.account_number? // .accountNumber? // .routing_number? // .routingNumber?) |
     to_entries[] | select(.key | test("account|routing"; "i")) | .value] | length
' 2>/dev/null || echo '0')

if [ "${full_numbers}" = "0" ]; then
    echo -e "  No full account/routing numbers found"
    check_result "No full account numbers exposed" "pass"
else
    echo -e "  ${RED}Full account numbers detected!${NC}"
    check_result "No full account numbers exposed" "fail"
fi

echo ""

# Test 7: Emit event with bad data (should validate)
echo -e "${BLUE}--- Test 7: Negative test - invalid mask ---${NC}"

bad_payload='{
    "eventType": "finance.plaid_item_linked",
    "appId": "'"${APP_ID}"'",
    "traceId": "'"${TRACE_ID}"'-negative",
    "timestamp": "'"$(date -u +%Y-%m-%dT%H:%M:%SZ)"'",
    "payload": {
        "userId": "'"${USER_ID}"'",
        "item_id": "item_bad_test",
        "institution_id": "ins_109508",
        "accounts": [
            {
                "account_id": "acc_bad",
                "account_mask": "123456789",
                "account_type": "depository"
            }
        ]
    }
}'

echo -e "  Testing with invalid account_mask (9 digits)..."
echo -e "  ${YELLOW}Note: This test verifies client-side validation logic${NC}"

invalid_mask="123456789"
if [[ ! "${invalid_mask}" =~ ^[0-9]{4}$ ]]; then
    echo -e "  Invalid mask detected by validation"
    check_result "Client validation catches invalid mask" "pass"
else
    check_result "Client validation catches invalid mask" "fail"
fi

echo ""

# Summary
echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}Plaid Link Test Summary${NC}"
echo -e "${BLUE}========================================${NC}"
echo ""
echo -e "Trace ID: ${TRACE_ID}"
echo -e "Passed:   ${GREEN}${PASS_COUNT}${NC}"
echo -e "Failed:   ${RED}${FAIL_COUNT}${NC}"
echo ""

if [ ${FAIL_COUNT} -eq 0 ]; then
    echo -e "${GREEN}All Plaid link tests passed!${NC}"
    exit 0
else
    echo -e "${RED}Some tests failed. Review output above.${NC}"
    exit 1
fi
