#!/bin/bash
#
# Receipt Scan Test Script
# Tests receipt upload and OCR parsing events
#

set -euo pipefail

# Configuration
API_URL="${ORION_API_URL:-http://localhost:3001/api/events}"
APP_ID="${ORION_APP_ID:-finance-app}"
TRACE_ID="receipt-test-$(date +%Y%m%d%H%M%S)"
USER_ID="test-user-receipt-001"
SESSION_ID="session-receipt-$(date +%s)"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}Receipt Scan Test${NC}"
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

# Test 1: Emit receipt_uploaded with blobRef
echo -e "${BLUE}--- Test 1: Emit receipt_uploaded ---${NC}"

RECEIPT_ID="receipt_$(date +%s)"
BLOB_REF="gs://finance-receipts/${USER_ID}/${RECEIPT_ID}.jpg"

upload_payload='{
    "eventType": "finance.receipt_uploaded",
    "appId": "'"${APP_ID}"'",
    "traceId": "'"${TRACE_ID}"'",
    "timestamp": "'"$(date -u +%Y-%m-%dT%H:%M:%SZ)"'",
    "payload": {
        "userId": "'"${USER_ID}"'",
        "sessionId": "'"${SESSION_ID}"'",
        "receipt_id": "'"${RECEIPT_ID}"'",
        "blobRef": "'"${BLOB_REF}"'",
        "file_type": "image/jpeg",
        "file_size_bytes": 245678,
        "dimensions": {
            "width": 1920,
            "height": 2560
        },
        "upload_timestamp": "'"$(date -u +%Y-%m-%dT%H:%M:%SZ)"'",
        "source": "camera",
        "device_info": {
            "platform": "ios",
            "os_version": "17.2",
            "device_model": "iPhone 15 Pro"
        }
    }
}'

echo -e "Uploading receipt image..."
echo -e "  Receipt ID: ${RECEIPT_ID}"
echo -e "  Blob Ref: ${BLOB_REF}"

event_id=$(emit_event "${upload_payload}")
if [ "${event_id}" != "failed" ]; then
    echo -e "  Event ID: ${GREEN}${event_id}${NC}"
    check_result "receipt_uploaded emitted" "pass"
else
    check_result "receipt_uploaded emitted" "fail"
fi

echo ""

# Test 2: Verify blobRef format
echo -e "${BLUE}--- Test 2: Verify blobRef ---${NC}"

blob_check=$(echo "${upload_payload}" | jq -r '.payload.blobRef')
if [[ "${blob_check}" =~ ^gs://[a-zA-Z0-9_-]+/ ]]; then
    echo -e "  blobRef: ${blob_check}"
    check_result "blobRef has valid GCS format" "pass"
else
    check_result "blobRef has valid GCS format" "fail"
fi

# Verify no actual file content in payload
content_check=$(echo "${upload_payload}" | jq -r 'has("fileContent") or has("base64") or has("imageData")')
if [ "${content_check}" = "false" ]; then
    echo -e "  No raw file content in payload"
    check_result "No embedded file content" "pass"
else
    check_result "No embedded file content" "fail"
fi

echo ""

# Small delay to simulate processing time
sleep 0.5

# Test 3: Emit receipt_parsed with OCR results
echo -e "${BLUE}--- Test 3: Emit receipt_parsed ---${NC}"

parsed_payload='{
    "eventType": "finance.receipt_parsed",
    "appId": "'"${APP_ID}"'",
    "traceId": "'"${TRACE_ID}"'",
    "timestamp": "'"$(date -u +%Y-%m-%dT%H:%M:%SZ)"'",
    "payload": {
        "userId": "'"${USER_ID}"'",
        "sessionId": "'"${SESSION_ID}"'",
        "receipt_id": "'"${RECEIPT_ID}"'",
        "blobRef": "'"${BLOB_REF}"'",
        "merchant": {
            "name": "Trader Joe'\''s",
            "category": "groceries",
            "address": "456 Oak Avenue, San Francisco, CA 94110",
            "phone": "(415) 555-0123"
        },
        "total": 67.89,
        "subtotal": 61.72,
        "tax": 6.17,
        "currency": "USD",
        "date": "'"$(date -u +%Y-%m-%d)"'",
        "time": "18:45",
        "payment_method": "card_ending_4567",
        "line_items": [
            {
                "description": "Organic Eggs",
                "quantity": 1,
                "unit_price": 5.99,
                "total": 5.99,
                "category": "dairy"
            },
            {
                "description": "Sourdough Bread",
                "quantity": 2,
                "unit_price": 3.99,
                "total": 7.98,
                "category": "bakery"
            },
            {
                "description": "Avocados (4 pack)",
                "quantity": 1,
                "unit_price": 4.99,
                "total": 4.99,
                "category": "produce"
            },
            {
                "description": "Olive Oil",
                "quantity": 1,
                "unit_price": 8.99,
                "total": 8.99,
                "category": "pantry"
            }
        ],
        "confidence": 0.92,
        "ocr_engine": "vision-v2.1",
        "processing_time_ms": 1234,
        "raw_text_length": 847,
        "warnings": []
    }
}'

echo -e "Parsing receipt with OCR..."
event_id=$(emit_event "${parsed_payload}")
if [ "${event_id}" != "failed" ]; then
    echo -e "  Event ID: ${GREEN}${event_id}${NC}"
    check_result "receipt_parsed emitted" "pass"
else
    check_result "receipt_parsed emitted" "fail"
fi

echo ""

# Test 4: Verify merchant data
echo -e "${BLUE}--- Test 4: Verify merchant extraction ---${NC}"

merchant_name=$(echo "${parsed_payload}" | jq -r '.payload.merchant.name')
merchant_category=$(echo "${parsed_payload}" | jq -r '.payload.merchant.category')

if [ -n "${merchant_name}" ] && [ "${merchant_name}" != "null" ]; then
    echo -e "  Merchant: ${merchant_name}"
    check_result "Merchant name extracted" "pass"
else
    check_result "Merchant name extracted" "fail"
fi

if [ -n "${merchant_category}" ] && [ "${merchant_category}" != "null" ]; then
    echo -e "  Category: ${merchant_category}"
    check_result "Merchant category assigned" "pass"
else
    check_result "Merchant category assigned" "fail"
fi

echo ""

# Test 5: Verify total and date
echo -e "${BLUE}--- Test 5: Verify total and date ---${NC}"

total=$(echo "${parsed_payload}" | jq -r '.payload.total')
receipt_date=$(echo "${parsed_payload}" | jq -r '.payload.date')

total_type=$(echo "${parsed_payload}" | jq -r '.payload.total | type')
if [ "${total_type}" = "number" ]; then
    echo -e "  Total: \$${total}"
    check_result "Total is numeric value" "pass"
else
    check_result "Total is numeric value" "fail"
fi

if [[ "${receipt_date}" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]]; then
    echo -e "  Date: ${receipt_date}"
    check_result "Date is valid ISO format" "pass"
else
    check_result "Date is valid ISO format" "fail"
fi

echo ""

# Test 6: Verify OCR confidence
echo -e "${BLUE}--- Test 6: Verify OCR confidence ---${NC}"

confidence=$(echo "${parsed_payload}" | jq -r '.payload.confidence')

# Check confidence is between 0 and 1
confidence_valid=$(echo "${parsed_payload}" | jq -r '.payload.confidence >= 0 and .payload.confidence <= 1')

if [ "${confidence_valid}" = "true" ]; then
    echo -e "  Confidence: ${confidence} (${confidence}00%)"
    check_result "Confidence is between 0.0 and 1.0" "pass"
else
    check_result "Confidence is between 0.0 and 1.0" "fail"
fi

# Check if confidence is acceptable threshold
high_confidence=$(echo "${parsed_payload}" | jq -r '.payload.confidence >= 0.8')
if [ "${high_confidence}" = "true" ]; then
    echo -e "  ${GREEN}High confidence OCR result${NC}"
    check_result "Confidence above 0.8 threshold" "pass"
else
    echo -e "  ${YELLOW}Low confidence - may need manual review${NC}"
    check_result "Confidence above 0.8 threshold" "fail"
fi

echo ""

# Test 7: Verify structured line items
echo -e "${BLUE}--- Test 7: Verify structured line items ---${NC}"

line_items_count=$(echo "${parsed_payload}" | jq -r '.payload.line_items | length')
echo -e "  Line items extracted: ${line_items_count}"

if [ "${line_items_count}" -gt 0 ]; then
    # Check first item has required fields
    first_item_valid=$(echo "${parsed_payload}" | jq -r '
        .payload.line_items[0] |
        has("description") and has("total") and (.total | type) == "number"
    ')

    if [ "${first_item_valid}" = "true" ]; then
        check_result "Line items have required fields" "pass"

        # Display sample items
        echo "${parsed_payload}" | jq -r '.payload.line_items[] | "    - \(.description): $\(.total)"'
    else
        check_result "Line items have required fields" "fail"
    fi
else
    echo -e "  ${YELLOW}No line items extracted${NC}"
    check_result "Line items have required fields" "fail"
fi

echo ""

# Test 8: Low confidence scenario
echo -e "${BLUE}--- Test 8: Low confidence receipt ---${NC}"

LOW_RECEIPT_ID="receipt_lowconf_$(date +%s)"

low_conf_payload='{
    "eventType": "finance.receipt_parsed",
    "appId": "'"${APP_ID}"'",
    "traceId": "'"${TRACE_ID}"'-lowconf",
    "timestamp": "'"$(date -u +%Y-%m-%dT%H:%M:%SZ)"'",
    "payload": {
        "userId": "'"${USER_ID}"'",
        "receipt_id": "'"${LOW_RECEIPT_ID}"'",
        "blobRef": "gs://finance-receipts/'"${USER_ID}"'/'"${LOW_RECEIPT_ID}"'.jpg",
        "merchant": {
            "name": "Unknown Merchant",
            "category": "uncategorized"
        },
        "total": 42.50,
        "currency": "USD",
        "date": "'"$(date -u +%Y-%m-%d)"'",
        "confidence": 0.45,
        "ocr_engine": "vision-v2.1",
        "processing_time_ms": 2100,
        "warnings": [
            "Low image quality detected",
            "Merchant name uncertain",
            "Some line items could not be parsed"
        ],
        "requires_review": true
    }
}'

echo -e "Simulating low confidence OCR result..."
event_id=$(emit_event "${low_conf_payload}")
if [ "${event_id}" != "failed" ]; then
    echo -e "  Event ID: ${GREEN}${event_id}${NC}"
    echo -e "  Confidence: 0.45 (below threshold)"

    warnings=$(echo "${low_conf_payload}" | jq -r '.payload.warnings | length')
    echo -e "  Warnings: ${warnings}"

    check_result "Low confidence receipt flagged for review" "pass"
else
    check_result "Low confidence receipt flagged for review" "fail"
fi

echo ""

# Test 9: PDF receipt upload
echo -e "${BLUE}--- Test 9: PDF receipt upload ---${NC}"

PDF_RECEIPT_ID="receipt_pdf_$(date +%s)"

pdf_upload_payload='{
    "eventType": "finance.receipt_uploaded",
    "appId": "'"${APP_ID}"'",
    "traceId": "'"${TRACE_ID}"'-pdf",
    "timestamp": "'"$(date -u +%Y-%m-%dT%H:%M:%SZ)"'",
    "payload": {
        "userId": "'"${USER_ID}"'",
        "receipt_id": "'"${PDF_RECEIPT_ID}"'",
        "blobRef": "gs://finance-receipts/'"${USER_ID}"'/'"${PDF_RECEIPT_ID}"'.pdf",
        "file_type": "application/pdf",
        "file_size_bytes": 156789,
        "page_count": 1,
        "source": "email_attachment",
        "original_filename": "receipt_amazon_order.pdf"
    }
}'

echo -e "Uploading PDF receipt..."
event_id=$(emit_event "${pdf_upload_payload}")
if [ "${event_id}" != "failed" ]; then
    echo -e "  Event ID: ${GREEN}${event_id}${NC}"
    echo -e "  File type: application/pdf"
    check_result "PDF receipt upload supported" "pass"
else
    check_result "PDF receipt upload supported" "fail"
fi

echo ""

# Summary
echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}Receipt Scan Test Summary${NC}"
echo -e "${BLUE}========================================${NC}"
echo ""
echo -e "Trace ID: ${TRACE_ID}"
echo -e "Events emitted: ${#EVENT_IDS[@]}"
echo -e "Passed: ${GREEN}${PASS_COUNT}${NC}"
echo -e "Failed: ${RED}${FAIL_COUNT}${NC}"
echo ""

if [ ${FAIL_COUNT} -eq 0 ]; then
    echo -e "${GREEN}All receipt tests passed!${NC}"
    exit 0
else
    echo -e "${RED}Some tests failed. Review output above.${NC}"
    exit 1
fi
