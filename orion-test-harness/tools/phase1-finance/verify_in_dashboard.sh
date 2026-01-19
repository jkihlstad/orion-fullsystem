#!/bin/bash
#
# Finance Dashboard Verification Script
# Verifies finance events are visible and properly masked in the Orion Dashboard
#

set -euo pipefail

# Configuration
API_URL="${ORION_API_URL:-http://localhost:3001/api/events}"
DASHBOARD_URL="${ORION_DASHBOARD_URL:-http://localhost:3000}"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}Finance Dashboard Verification${NC}"
echo -e "${BLUE}========================================${NC}"
echo ""
echo -e "API URL:       ${API_URL}"
echo -e "Dashboard URL: ${DASHBOARD_URL}"
echo ""

# Track verification results
PASS_COUNT=0
FAIL_COUNT=0

# Function to check verification result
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

# Fetch all finance events
echo -e "${YELLOW}Fetching finance events...${NC}"
echo ""

# Query events with finance.* filter
response=$(curl -s "${API_URL}?eventType=finance" 2>/dev/null || echo '{"events":[]}')

# Try to extract events array (handle different API response formats)
events=$(echo "${response}" | jq -r '.events // . | if type == "array" then . else [] end' 2>/dev/null || echo '[]')
event_count=$(echo "${events}" | jq -r 'length' 2>/dev/null || echo '0')

echo -e "Found ${event_count} finance events"
echo ""

# Verification 1: Check for required event types
echo -e "${BLUE}--- Event Type Verification ---${NC}"

check_event_exists() {
    local event_type="$1"
    local found=$(echo "${events}" | jq -r --arg type "${event_type}" '[.[] | select(.eventType == $type)] | length' 2>/dev/null || echo '0')

    if [ "${found}" -gt 0 ]; then
        echo -e "  Found ${found} ${event_type} event(s)"
        return 0
    else
        echo -e "  ${YELLOW}No ${event_type} events found${NC}"
        return 1
    fi
}

# Check for plaid_item_linked
if check_event_exists "finance.plaid_item_linked"; then
    check_result "finance.plaid_item_linked exists" "pass"
else
    check_result "finance.plaid_item_linked exists" "fail"
fi

# Check for transactions_sync_completed
if check_event_exists "finance.transactions_sync_completed"; then
    check_result "finance.transactions_sync_completed exists" "pass"
else
    check_result "finance.transactions_sync_completed exists" "fail"
fi

# Check for receipt_uploaded
if check_event_exists "finance.receipt_uploaded"; then
    check_result "finance.receipt_uploaded exists" "pass"
else
    check_result "finance.receipt_uploaded exists" "fail"
fi

# Check for receipt_parsed
if check_event_exists "finance.receipt_parsed"; then
    check_result "finance.receipt_parsed exists" "pass"
else
    check_result "finance.receipt_parsed exists" "fail"
fi

echo ""

# Verification 2: Account Masking Check
echo -e "${BLUE}--- Security: Account Masking Verification ---${NC}"

# Check for exposed access tokens
access_token_check=$(echo "${events}" | jq -r '[.. | strings | select(test("access[-_]?token"; "i"))] | length' 2>/dev/null || echo '0')
if [ "${access_token_check}" = "0" ]; then
    check_result "No access tokens exposed" "pass"
else
    check_result "No access tokens exposed" "fail"
    echo -e "    ${RED}WARNING: Found potential access token references!${NC}"
fi

# Check for full account numbers (more than 4 consecutive digits in account context)
full_account_check=$(echo "${events}" | jq -r '
    [.. | objects | select(.account_number? or .accountNumber?) |
     .account_number // .accountNumber |
     select(. != null and (. | tostring | test("^[0-9]{5,}$")))] | length
' 2>/dev/null || echo '0')

if [ "${full_account_check}" = "0" ]; then
    check_result "No full account numbers exposed" "pass"
else
    check_result "No full account numbers exposed" "fail"
    echo -e "    ${RED}WARNING: Found potential full account numbers!${NC}"
fi

# Check that account_mask fields only contain 4 digits
mask_format_check=$(echo "${events}" | jq -r '
    [.. | objects | select(.account_mask?) |
     .account_mask | select(. != null) |
     select((. | tostring | test("^[0-9]{4}$")) | not)] | length
' 2>/dev/null || echo '0')

if [ "${mask_format_check}" = "0" ]; then
    check_result "Account masks properly formatted (4 digits)" "pass"
else
    check_result "Account masks properly formatted (4 digits)" "fail"
fi

echo ""

# Verification 3: Payload Structure Check
echo -e "${BLUE}--- Payload Structure Verification ---${NC}"

# Check plaid_item_linked has required fields
plaid_check=$(echo "${events}" | jq -r '
    [.[] | select(.eventType == "finance.plaid_item_linked") |
     select(.payload.item_id and .payload.institution_id and .payload.accounts)] | length
' 2>/dev/null || echo '0')

if [ "${plaid_check}" -gt 0 ]; then
    check_result "plaid_item_linked has required fields" "pass"
else
    check_result "plaid_item_linked has required fields" "fail"
fi

# Check transactions_sync_completed has counts
sync_check=$(echo "${events}" | jq -r '
    [.[] | select(.eventType == "finance.transactions_sync_completed") |
     select(.payload.added_count != null and .payload.modified_count != null)] | length
' 2>/dev/null || echo '0')

if [ "${sync_check}" -gt 0 ]; then
    check_result "transactions_sync_completed has count fields" "pass"
else
    check_result "transactions_sync_completed has count fields" "fail"
fi

# Check receipt_uploaded has blobRef
upload_check=$(echo "${events}" | jq -r '
    [.[] | select(.eventType == "finance.receipt_uploaded") |
     select(.payload.blobRef)] | length
' 2>/dev/null || echo '0')

if [ "${upload_check}" -gt 0 ]; then
    check_result "receipt_uploaded has blobRef" "pass"
else
    check_result "receipt_uploaded has blobRef" "fail"
fi

# Check receipt_parsed has OCR data
parsed_check=$(echo "${events}" | jq -r '
    [.[] | select(.eventType == "finance.receipt_parsed") |
     select(.payload.merchant and .payload.total != null and .payload.confidence != null)] | length
' 2>/dev/null || echo '0')

if [ "${parsed_check}" -gt 0 ]; then
    check_result "receipt_parsed has OCR data" "pass"
else
    check_result "receipt_parsed has OCR data" "fail"
fi

echo ""

# Summary
echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}Verification Summary${NC}"
echo -e "${BLUE}========================================${NC}"
echo ""
echo -e "Passed: ${GREEN}${PASS_COUNT}${NC}"
echo -e "Failed: ${RED}${FAIL_COUNT}${NC}"
echo ""

if [ ${FAIL_COUNT} -eq 0 ]; then
    echo -e "${GREEN}All verifications passed!${NC}"
    echo ""
    echo -e "Dashboard URL: ${DASHBOARD_URL}"
    echo -e "To view events manually:"
    echo -e "  1. Open ${DASHBOARD_URL} in browser"
    echo -e "  2. Navigate to Events tab"
    echo -e "  3. Filter: eventType startsWith \"finance.\""
    exit 0
else
    echo -e "${RED}Some verifications failed. See details above.${NC}"
    echo ""
    echo -e "Troubleshooting:"
    echo -e "  1. Run ./golden_flow.sh to emit test events"
    echo -e "  2. Check API connectivity: curl ${API_URL}"
    echo -e "  3. Review event payloads for missing fields"
    exit 1
fi
