#!/bin/bash
#
# Email App - Send Email Tests
# Tests compose and send with attachments
#
# Verifies:
# - email.message_sent event emitted
# - email.attachment_uploaded event emitted (with blobRef)
# - NO email body content in payload
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/http.sh"
load_env

echo ""
echo "============================================================"
echo "  EMAIL APP - SEND EMAIL TESTS"
echo "============================================================"
echo ""

# Generate trace ID
SHORT_ID=$(generate_uuid | cut -c1-5)
TRACE_ID="email-send-$(date +%Y%m%d)-${SHORT_ID}"
echo "TraceId: $TRACE_ID"
echo ""

# Track results
TESTS_PASSED=0
TESTS_FAILED=0
SAFETY_PASSED=0
SAFETY_FAILED=0

# Generate refs
ACCOUNT_REF="account-$(generate_uuid | sha256sum | cut -c1-16)"

# Safety check function
check_payload_safety() {
    local payload="$1"
    local context="$2"
    local has_violation=false

    # Check for email body patterns
    local forbidden_patterns=(
        "emailBody"
        "messageBody"
        "htmlBody"
        "textBody"
        "emailContent"
        "bodyContent"
        "rawBody"
    )

    for pattern in "${forbidden_patterns[@]}"; do
        if echo "$payload" | grep -qi "$pattern"; then
            print_failure "[SAFETY VIOLATION] Found '$pattern' in $context!"
            has_violation=true
        fi
    done

    if $has_violation; then
        ((SAFETY_FAILED++))
        return 1
    else
        echo -e "\033[0;32m[SAFE]\033[0m No forbidden content in $context"
        ((SAFETY_PASSED++))
        return 0
    fi
}

# Check for JWT authentication
if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - cannot run authenticated tests"
    print_info "Set CLERK_JWT in tools/.env or tools/env.sh to enable tests"
    exit 1
fi

# ==============================================================
# Test 1: Send Simple Email (no attachments)
# ==============================================================
print_step "1" "Send Simple Email (no attachments)"

MESSAGE_REF_1="msg-$(generate_uuid | sha256sum | cut -c1-16)"
RECIPIENT_REF_1="recipient-$(generate_uuid | sha256sum | cut -c1-16)"

print_info "Emitting email.message_sent (simple)..."

message_event_id_1=$(generate_uuid)
sent_at_1=$(get_iso_timestamp)

message_body_1=$(cat <<EOF
{
    "events": [
        {
            "id": "${message_event_id_1}",
            "type": "email.message_sent",
            "category": "email",
            "timestamp": "${sent_at_1}",
            "source": "email-send-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "messageRef": "${MESSAGE_REF_1}",
                "accountRef": "${ACCOUNT_REF}",
                "recipientRef": "${RECIPIENT_REF_1}",
                "recipientCount": 1,
                "subject": "Quick question about the project",
                "sentAt": "${sent_at_1}",
                "hasAttachments": false,
                "bodyLength": 145,
                "isReply": false,
                "isForward": false
            },
            "metadata": {
                "testRun": true,
                "testId": "send-simple",
                "windowF": true
            }
        }
    ]
}
EOF
)

check_payload_safety "$message_body_1" "message_sent (simple)"

response=$(http_post "$PATH_EVENTS_INGEST" "$message_body_1")
status=$(get_status "$response")

if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
    print_success "email.message_sent event ingested (simple)"
    print_info "  -> messageRef: $MESSAGE_REF_1"
    print_info "  -> recipientRef: $RECIPIENT_REF_1"
    print_info "  -> subject: 'Quick question about the project'"
    store_event_id "email" "$message_event_id_1"
    ((TESTS_PASSED++))
else
    print_failure "Failed to ingest message_sent simple (status: $status)"
    ((TESTS_FAILED++))
fi

# ==============================================================
# Test 2: Send Email with Attachment
# ==============================================================
print_step "2" "Send Email with Attachment"

MESSAGE_REF_2="msg-$(generate_uuid | sha256sum | cut -c1-16)"
RECIPIENT_REF_2="recipient-$(generate_uuid | sha256sum | cut -c1-16)"
BLOB_REF="blob-$(generate_uuid)"

# First, emit attachment_uploaded
print_info "Emitting email.attachment_uploaded..."

attachment_event_id=$(generate_uuid)

attachment_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${attachment_event_id}",
            "type": "email.attachment_uploaded",
            "category": "email",
            "timestamp": "$(get_iso_timestamp)",
            "source": "email-send-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "blobRef": "${BLOB_REF}",
                "messageRef": "${MESSAGE_REF_2}",
                "fileName": "Q4-Report.pdf",
                "mimeType": "application/pdf",
                "sizeBytes": 2457600,
                "uploadDuration": 1250
            },
            "metadata": {
                "testRun": true,
                "testId": "send-attachment-upload",
                "windowF": true
            }
        }
    ]
}
EOF
)

check_payload_safety "$attachment_body" "attachment_uploaded"

response=$(http_post "$PATH_EVENTS_INGEST" "$attachment_body")
status=$(get_status "$response")

if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
    print_success "email.attachment_uploaded event ingested"
    print_info "  -> blobRef: $BLOB_REF"
    print_info "  -> fileName: Q4-Report.pdf"
    print_info "  -> sizeBytes: 2457600"
    store_event_id "email" "$attachment_event_id"
else
    print_failure "Failed to ingest attachment_uploaded (status: $status)"
    ((TESTS_FAILED++))
fi

# Now emit message_sent with attachment
print_info "Emitting email.message_sent (with attachment)..."

message_event_id_2=$(generate_uuid)
sent_at_2=$(get_iso_timestamp)

message_body_2=$(cat <<EOF
{
    "events": [
        {
            "id": "${message_event_id_2}",
            "type": "email.message_sent",
            "category": "email",
            "timestamp": "${sent_at_2}",
            "source": "email-send-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "messageRef": "${MESSAGE_REF_2}",
                "accountRef": "${ACCOUNT_REF}",
                "recipientRef": "${RECIPIENT_REF_2}",
                "recipientCount": 3,
                "subject": "Q4 Report - Please Review",
                "sentAt": "${sent_at_2}",
                "hasAttachments": true,
                "attachmentCount": 1,
                "attachmentRefs": ["${BLOB_REF}"],
                "totalAttachmentSize": 2457600,
                "bodyLength": 350,
                "isReply": false,
                "isForward": false
            },
            "metadata": {
                "testRun": true,
                "testId": "send-with-attachment",
                "windowF": true
            }
        }
    ]
}
EOF
)

check_payload_safety "$message_body_2" "message_sent (with attachment)"

response=$(http_post "$PATH_EVENTS_INGEST" "$message_body_2")
status=$(get_status "$response")

if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
    print_success "email.message_sent event ingested (with attachment)"
    print_info "  -> messageRef: $MESSAGE_REF_2"
    print_info "  -> hasAttachments: true"
    print_info "  -> attachmentRefs: [$BLOB_REF]"
    store_event_id "email" "$message_event_id_2"
    ((TESTS_PASSED++))
else
    print_failure "Failed to ingest message_sent with attachment (status: $status)"
    ((TESTS_FAILED++))
fi

# ==============================================================
# Test 3: Send Reply
# ==============================================================
print_step "3" "Send Reply to Thread"

MESSAGE_REF_3="msg-$(generate_uuid | sha256sum | cut -c1-16)"
THREAD_REF="thread-$(generate_uuid | sha256sum | cut -c1-16)"
RECIPIENT_REF_3="recipient-$(generate_uuid | sha256sum | cut -c1-16)"

print_info "Emitting email.message_sent (reply)..."

message_event_id_3=$(generate_uuid)
sent_at_3=$(get_iso_timestamp)

message_body_3=$(cat <<EOF
{
    "events": [
        {
            "id": "${message_event_id_3}",
            "type": "email.message_sent",
            "category": "email",
            "timestamp": "${sent_at_3}",
            "source": "email-send-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "messageRef": "${MESSAGE_REF_3}",
                "accountRef": "${ACCOUNT_REF}",
                "threadRef": "${THREAD_REF}",
                "recipientRef": "${RECIPIENT_REF_3}",
                "recipientCount": 1,
                "subject": "Re: Project Update",
                "sentAt": "${sent_at_3}",
                "hasAttachments": false,
                "bodyLength": 89,
                "isReply": true,
                "isForward": false,
                "inReplyToRef": "msg-original-abc123"
            },
            "metadata": {
                "testRun": true,
                "testId": "send-reply",
                "windowF": true
            }
        }
    ]
}
EOF
)

check_payload_safety "$message_body_3" "message_sent (reply)"

response=$(http_post "$PATH_EVENTS_INGEST" "$message_body_3")
status=$(get_status "$response")

if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
    print_success "email.message_sent event ingested (reply)"
    print_info "  -> isReply: true"
    print_info "  -> threadRef: $THREAD_REF"
    store_event_id "email" "$message_event_id_3"
    ((TESTS_PASSED++))
else
    print_failure "Failed to ingest message_sent reply (status: $status)"
    ((TESTS_FAILED++))
fi

# ==============================================================
# Test 4: Send Failed
# ==============================================================
print_step "4" "Send Failure Handling"

MESSAGE_REF_4="msg-$(generate_uuid | sha256sum | cut -c1-16)"

print_info "Emitting email.send_failed..."

send_failed_id=$(generate_uuid)

send_failed_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${send_failed_id}",
            "type": "email.send_failed",
            "category": "email",
            "timestamp": "$(get_iso_timestamp)",
            "source": "email-send-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "messageRef": "${MESSAGE_REF_4}",
                "accountRef": "${ACCOUNT_REF}",
                "reason": "invalid_recipient",
                "errorCode": "RECIPIENT_NOT_FOUND",
                "recipientCount": 1,
                "subject": "Test Email",
                "retryable": false
            },
            "metadata": {
                "testRun": true,
                "testId": "send-failed",
                "windowF": true
            }
        }
    ]
}
EOF
)

check_payload_safety "$send_failed_body" "send_failed"

response=$(http_post "$PATH_EVENTS_INGEST" "$send_failed_body")
status=$(get_status "$response")

if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
    print_success "email.send_failed event ingested"
    print_info "  -> reason: invalid_recipient"
    print_info "  -> retryable: false"
    store_event_id "email" "$send_failed_id"
    ((TESTS_PASSED++))
else
    print_failure "Failed to ingest send_failed (status: $status)"
    ((TESTS_FAILED++))
fi

# ==============================================================
# Summary
# ==============================================================
echo ""
echo "============================================================"
echo "  SEND EMAIL TEST SUMMARY"
echo "============================================================"
echo ""
print_info "Tests Passed: $TESTS_PASSED / 4"
print_info "Tests Failed: $TESTS_FAILED"
print_info "Safety Checks Passed: $SAFETY_PASSED"
print_info "Safety Checks Failed: $SAFETY_FAILED"
print_info "TraceId: $TRACE_ID"
print_info "AccountRef: $ACCOUNT_REF"
echo ""

# Save results
mkdir -p "$SPINE_STATE_DIR"
cat > "$SPINE_STATE_DIR/email_send_tests.json" <<EOF
{
    "testsPassed": $TESTS_PASSED,
    "testsFailed": $TESTS_FAILED,
    "safetyPassed": $SAFETY_PASSED,
    "safetyFailed": $SAFETY_FAILED,
    "blobRef": "$BLOB_REF",
    "traceId": "$TRACE_ID",
    "accountRef": "$ACCOUNT_REF",
    "timestamp": "$(get_iso_timestamp)"
}
EOF

if [[ $TESTS_PASSED -eq 4 && $SAFETY_FAILED -eq 0 ]]; then
    print_success "All send email tests passed!"
    echo -e "\033[0;32m[SAFE]\033[0m All safety checks passed - no email body content in any payload"
    exit 0
else
    print_failure "Some send email tests failed"
    if [[ $SAFETY_FAILED -gt 0 ]]; then
        print_failure "SAFETY VIOLATIONS DETECTED: $SAFETY_FAILED"
    fi
    exit 1
fi
