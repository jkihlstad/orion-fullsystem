#!/bin/bash
#
# Finance App Golden Flow Test
# Executes the complete Finance app event sequence:
# FI-1: Session start, FI-2: Plaid link, FI-3: Transaction sync, FI-4: Receipt capture
#

set -euo pipefail

# Configuration
API_URL="${ORION_API_URL:-http://localhost:3001/api/events}"
APP_ID="${ORION_APP_ID:-finance-app}"
TRACE_ID="finance-test-$(date +%Y%m%d)"
SESSION_ID="session-$(uuidgen 2>/dev/null || cat /proc/sys/kernel/random/uuid 2>/dev/null || echo "test-$$-$(date +%s)")"
USER_ID="test-user-finance-001"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}Finance App Golden Flow Test${NC}"
echo -e "${BLUE}========================================${NC}"
echo ""
echo -e "API URL:   ${API_URL}"
echo -e "App ID:    ${APP_ID}"
echo -e "Trace ID:  ${TRACE_ID}"
echo -e "Session:   ${SESSION_ID}"
echo ""

# Array to store event IDs
declare -a EVENT_IDS=()

# Function to emit event and capture ID
emit_event() {
    local event_type="$1"
    local payload="$2"
    local description="$3"

    echo -e "${YELLOW}Emitting: ${event_type}${NC}"
    echo -e "  ${description}"

    response=$(curl -s -X POST "${API_URL}" \
        -H "Content-Type: application/json" \
        -d "${payload}")

    event_id=$(echo "${response}" | jq -r '.id // .eventId // "unknown"')

    if [ "${event_id}" != "unknown" ] && [ "${event_id}" != "null" ]; then
        echo -e "  ${GREEN}Success: Event ID = ${event_id}${NC}"
        EVENT_IDS+=("${event_id}")
        return 0
    else
        echo -e "  ${RED}Failed: ${response}${NC}"
        return 1
    fi
}

# FI-1: Session Started
echo -e "\n${BLUE}--- FI-1: Session Started ---${NC}"
emit_event "finance.session_started" '{
    "eventType": "finance.session_started",
    "appId": "'"${APP_ID}"'",
    "traceId": "'"${TRACE_ID}"'",
    "timestamp": "'"$(date -u +%Y-%m-%dT%H:%M:%SZ)"'",
    "payload": {
        "userId": "'"${USER_ID}"'",
        "sessionId": "'"${SESSION_ID}"'",
        "platform": "ios",
        "appVersion": "2.5.0",
        "features": ["plaid", "receipts", "budgets"]
    }
}' "User begins finance app session"

# Small delay between events
sleep 0.5

# FI-2: Plaid Item Linked (sandbox account)
echo -e "\n${BLUE}--- FI-2: Plaid Item Linked ---${NC}"
ITEM_ID="item_sandbox_$(date +%s)"
emit_event "finance.plaid_item_linked" '{
    "eventType": "finance.plaid_item_linked",
    "appId": "'"${APP_ID}"'",
    "traceId": "'"${TRACE_ID}"'",
    "timestamp": "'"$(date -u +%Y-%m-%dT%H:%M:%SZ)"'",
    "payload": {
        "userId": "'"${USER_ID}"'",
        "sessionId": "'"${SESSION_ID}"'",
        "item_id": "'"${ITEM_ID}"'",
        "institution_id": "ins_109508",
        "institution_name": "First Platypus Bank",
        "accounts": [
            {
                "account_id": "acc_checking_001",
                "account_mask": "1234",
                "account_type": "depository",
                "account_subtype": "checking",
                "name": "Plaid Checking"
            },
            {
                "account_id": "acc_savings_001",
                "account_mask": "5678",
                "account_type": "depository",
                "account_subtype": "savings",
                "name": "Plaid Saving"
            }
        ],
        "link_session_id": "link-sandbox-'"${SESSION_ID}"'",
        "consent_expiration": null
    }
}' "User connects sandbox bank account via Plaid"

sleep 0.5

# FI-3: Transactions Sync Completed
echo -e "\n${BLUE}--- FI-3: Transaction Sync Completed ---${NC}"
emit_event "finance.transactions_sync_completed" '{
    "eventType": "finance.transactions_sync_completed",
    "appId": "'"${APP_ID}"'",
    "traceId": "'"${TRACE_ID}"'",
    "timestamp": "'"$(date -u +%Y-%m-%dT%H:%M:%SZ)"'",
    "payload": {
        "userId": "'"${USER_ID}"'",
        "sessionId": "'"${SESSION_ID}"'",
        "item_id": "'"${ITEM_ID}"'",
        "added_count": 45,
        "modified_count": 3,
        "removed_count": 0,
        "sync_cursor": "cursor_'"$(date +%s)"'_next",
        "accounts_synced": 2,
        "date_range": {
            "start": "'"$(date -u -v-30d +%Y-%m-%d 2>/dev/null || date -u -d '30 days ago' +%Y-%m-%d 2>/dev/null || echo '2024-01-01')"'",
            "end": "'"$(date -u +%Y-%m-%d)"'"
        },
        "sync_duration_ms": 1234,
        "is_initial_sync": true
    }
}' "Initial transaction fetch completed with summary counts"

sleep 0.5

# FI-4a: Receipt Uploaded
echo -e "\n${BLUE}--- FI-4a: Receipt Uploaded ---${NC}"
RECEIPT_ID="receipt_$(date +%s)"
emit_event "finance.receipt_uploaded" '{
    "eventType": "finance.receipt_uploaded",
    "appId": "'"${APP_ID}"'",
    "traceId": "'"${TRACE_ID}"'",
    "timestamp": "'"$(date -u +%Y-%m-%dT%H:%M:%SZ)"'",
    "payload": {
        "userId": "'"${USER_ID}"'",
        "sessionId": "'"${SESSION_ID}"'",
        "receipt_id": "'"${RECEIPT_ID}"'",
        "blobRef": "gs://finance-receipts/'"${USER_ID}"'/'"${RECEIPT_ID}"'.jpg",
        "file_type": "image/jpeg",
        "file_size_bytes": 245678,
        "upload_timestamp": "'"$(date -u +%Y-%m-%dT%H:%M:%SZ)"'",
        "source": "camera"
    }
}' "User uploads receipt image for processing"

sleep 0.5

# FI-4b: Receipt Parsed
echo -e "\n${BLUE}--- FI-4b: Receipt Parsed ---${NC}"
emit_event "finance.receipt_parsed" '{
    "eventType": "finance.receipt_parsed",
    "appId": "'"${APP_ID}"'",
    "traceId": "'"${TRACE_ID}"'",
    "timestamp": "'"$(date -u +%Y-%m-%dT%H:%M:%SZ)"'",
    "payload": {
        "userId": "'"${USER_ID}"'",
        "sessionId": "'"${SESSION_ID}"'",
        "receipt_id": "'"${RECEIPT_ID}"'",
        "blobRef": "gs://finance-receipts/'"${USER_ID}"'/'"${RECEIPT_ID}"'.jpg",
        "merchant": {
            "name": "Whole Foods Market",
            "category": "groceries",
            "address": "123 Main Street, San Francisco, CA 94102"
        },
        "total": 87.43,
        "currency": "USD",
        "subtotal": 79.48,
        "tax": 7.95,
        "date": "'"$(date -u +%Y-%m-%d)"'",
        "time": "14:32",
        "payment_method": "card_ending_1234",
        "line_items": [
            {"description": "Organic Bananas", "quantity": 2, "unit_price": 1.99, "total": 3.98},
            {"description": "Almond Milk", "quantity": 1, "unit_price": 5.49, "total": 5.49},
            {"description": "Mixed Greens", "quantity": 1, "unit_price": 6.99, "total": 6.99}
        ],
        "confidence": 0.94,
        "ocr_engine": "vision-v2",
        "processing_time_ms": 892
    }
}' "Receipt OCR completed with structured data"

# Summary
echo -e "\n${BLUE}========================================${NC}"
echo -e "${BLUE}Golden Flow Summary${NC}"
echo -e "${BLUE}========================================${NC}"
echo ""
echo -e "Trace ID: ${GREEN}${TRACE_ID}${NC}"
echo ""
echo -e "Events Emitted: ${#EVENT_IDS[@]}"
for i in "${!EVENT_IDS[@]}"; do
    echo -e "  $((i+1)). ${EVENT_IDS[$i]}"
done

echo ""
if [ ${#EVENT_IDS[@]} -eq 5 ]; then
    echo -e "${GREEN}All 5 golden flow events emitted successfully!${NC}"
    echo ""
    echo -e "Next steps:"
    echo -e "  1. Run ./verify_in_dashboard.sh to confirm events in dashboard"
    echo -e "  2. Filter by traceId: ${TRACE_ID}"
    exit 0
else
    echo -e "${RED}Warning: Expected 5 events, got ${#EVENT_IDS[@]}${NC}"
    exit 1
fi
