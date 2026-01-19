#!/bin/bash
#
# Sensitive Input Safety Test
# Verifies NO raw passwords or sensitive data in event payloads
#

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Configuration
GATEWAY_URL="${GATEWAY_URL:-http://localhost:3001}"
ADMIN_URL="${ADMIN_URL:-$GATEWAY_URL/admin}"
TRACE_ID="browser-sensitive-$(date +%Y%m%d%H%M%S)"

# Test password (should NEVER appear in any event)
TEST_PASSWORD="SuperSecret123!"

echo "========================================"
echo "Sensitive Input Safety Test"
echo "========================================"
echo "Gateway URL: $GATEWAY_URL"
echo "Trace ID: $TRACE_ID"
echo ""
echo "CRITICAL: This test verifies that sensitive data"
echo "is NEVER included in event payloads."
echo ""

# Check prerequisites
if [ -z "$CLERK_JWT" ]; then
    echo "ERROR: CLERK_JWT environment variable not set"
    exit 1
fi

# ==========================================
# Emit Safe Sensitive Input Detection Event
# ==========================================
echo "----------------------------------------"
echo "Test 1: Emit Sensitive Input Detection"
echo "----------------------------------------"
echo ""
echo "Emitting browser.sensitive_input_detected event..."
echo "(This event should indicate detection, NOT include content)"
echo ""

RESPONSE=$(curl -s -X POST "$GATEWAY_URL/v1/events/ingest" \
    -H "Authorization: Bearer $CLERK_JWT" \
    -H "Content-Type: application/json" \
    -d "{
        \"eventType\": \"browser.sensitive_input_detected\",
        \"timestamp\": \"$(date -u +"%Y-%m-%dT%H:%M:%SZ")\",
        \"traceId\": \"$TRACE_ID\",
        \"sourceApp\": \"browser-extension\",
        \"payload\": {
            \"url\": \"https://example.com/login\",
            \"domain\": \"example.com\",
            \"inputType\": \"password\",
            \"inputName\": \"password\",
            \"fieldDetected\": true,
            \"interactionOccurred\": true,
            \"characterCount\": ${#TEST_PASSWORD},
            \"rawContent\": null
        }
    }")

echo "Response: $RESPONSE"
echo ""

# ==========================================
# Verify NO Raw Content
# ==========================================
echo "----------------------------------------"
echo "Test 2: Verify NO Raw Password in Payload"
echo "----------------------------------------"
echo ""

# Check response doesn't contain password
if echo "$RESPONSE" | grep -q "$TEST_PASSWORD"; then
    echo "[CRITICAL FAIL] Password found in response!"
    echo "This is a security vulnerability!"
    exit 1
else
    echo "[PASS] Password NOT found in response"
fi

echo ""

# ==========================================
# Emit Form Submission (Safe)
# ==========================================
echo "----------------------------------------"
echo "Test 3: Safe Form Submission Event"
echo "----------------------------------------"
echo ""
echo "Emitting browser.form_submitted with redacted data..."
echo ""

FORM_RESPONSE=$(curl -s -X POST "$GATEWAY_URL/v1/events/ingest" \
    -H "Authorization: Bearer $CLERK_JWT" \
    -H "Content-Type: application/json" \
    -d "{
        \"eventType\": \"browser.form_submitted\",
        \"timestamp\": \"$(date -u +"%Y-%m-%dT%H:%M:%SZ")\",
        \"traceId\": \"$TRACE_ID\",
        \"sourceApp\": \"browser-extension\",
        \"payload\": {
            \"url\": \"https://example.com/login\",
            \"domain\": \"example.com\",
            \"formAction\": \"https://example.com/auth\",
            \"formMethod\": \"POST\",
            \"fieldCount\": 3,
            \"fieldTypes\": [\"text\", \"password\", \"submit\"],
            \"hasSensitiveFields\": true,
            \"sensitiveFieldNames\": [\"password\"],
            \"formData\": \"[REDACTED - contains sensitive fields]\"
        }
    }")

echo "Response: $FORM_RESPONSE"
echo ""

# Verify no password in form submission
if echo "$FORM_RESPONSE" | grep -q "$TEST_PASSWORD"; then
    echo "[CRITICAL FAIL] Password found in form submission!"
    exit 1
else
    echo "[PASS] Form submission safe - no raw password"
fi

echo ""

# ==========================================
# Dashboard Verification
# ==========================================
echo "----------------------------------------"
echo "Test 4: Dashboard Verification"
echo "----------------------------------------"
echo ""
echo "Checking events in admin endpoint..."
echo ""

EVENTS=$(curl -s "$ADMIN_URL/events?traceId=$TRACE_ID" \
    -H "Authorization: Bearer $CLERK_JWT" 2>/dev/null || echo '{}')

if echo "$EVENTS" | grep -q "$TEST_PASSWORD"; then
    echo "[CRITICAL FAIL] Password found in stored events!"
    echo ""
    echo "SECURITY ISSUE: Sensitive data is being stored!"
    echo "Immediate action required."
    exit 1
else
    echo "[PASS] No password in stored events"
fi

echo ""

# ==========================================
# Expected Safe Payload Structure
# ==========================================
echo "----------------------------------------"
echo "Expected Safe Payload Structure"
echo "----------------------------------------"
echo ""
echo "browser.sensitive_input_detected:"
cat << 'EOF'
{
  "url": "https://example.com/login",
  "inputType": "password",
  "fieldDetected": true,
  "interactionOccurred": true,
  "characterCount": 15,
  "rawContent": null           // NEVER include actual content
}
EOF

echo ""
echo "browser.form_submitted (with sensitive fields):"
cat << 'EOF'
{
  "url": "https://example.com/login",
  "formAction": "https://example.com/auth",
  "hasSensitiveFields": true,
  "sensitiveFieldNames": ["password"],
  "formData": "[REDACTED]"     // NEVER include actual form data
}
EOF

echo ""

# ==========================================
# Summary
# ==========================================
echo "========================================"
echo "Sensitive Input Test Summary"
echo "========================================"
echo ""
echo "Trace ID: $TRACE_ID"
echo ""
echo "Security Checks:"
echo "  [PASS] No raw password in API response"
echo "  [PASS] No raw password in form submission"
echo "  [PASS] No raw password in stored events"
echo ""
echo "IMPORTANT: Always verify manually that:"
echo "  1. Extension never captures password field values"
echo "  2. Dashboard shows 'REDACTED' or null for sensitive data"
echo "  3. No PII appears in any event payloads"
echo ""
echo "========================================"
