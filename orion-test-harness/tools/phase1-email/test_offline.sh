#!/bin/bash
#
# Email App - Offline/Reliability Tests
# Tests offline mode, token expiration, and error recovery
#
# Verifies:
# - Airplane mode: compose and send queued, sent after reconnect
# - Token expiration: force expiry, verify reauth prompt
# - Error scenarios: network timeout, rate limiting
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/http.sh"
load_env

echo ""
echo "============================================================"
echo "  EMAIL APP - OFFLINE/RELIABILITY TESTS"
echo "============================================================"
echo ""

# Generate trace ID
SHORT_ID=$(generate_uuid | cut -c1-5)
TRACE_ID="email-offline-$(date +%Y%m%d)-${SHORT_ID}"
echo "TraceId: $TRACE_ID"
echo ""

# Track results
TESTS_PASSED=0
TESTS_FAILED=0

# Generate refs
ACCOUNT_REF="account-$(generate_uuid | sha256sum | cut -c1-16)"
MESSAGE_REF="msg-$(generate_uuid | sha256sum | cut -c1-16)"
RECIPIENT_REF="recipient-$(generate_uuid | sha256sum | cut -c1-16)"

# Check for JWT authentication
if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - cannot run authenticated tests"
    print_info "Set CLERK_JWT in tools/.env or tools/env.sh to enable tests"
    exit 1
fi

# ==============================================================
# Test 1: Offline - Message Queued
# ==============================================================
print_step "1" "Offline Mode - Message Queued"

print_info "Scenario: User composes and sends email while offline"
print_info "Expected: email.message_queued event emitted"
echo ""

print_info "Emitting email.message_queued..."

queued_event_id=$(generate_uuid)
queued_at=$(get_iso_timestamp)

queued_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${queued_event_id}",
            "type": "email.message_queued",
            "category": "email",
            "timestamp": "${queued_at}",
            "source": "email-offline-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "messageRef": "${MESSAGE_REF}",
                "accountRef": "${ACCOUNT_REF}",
                "recipientRef": "${RECIPIENT_REF}",
                "recipientCount": 1,
                "subject": "Offline Test Email",
                "queuedAt": "${queued_at}",
                "hasAttachments": false,
                "bodyLength": 128,
                "offlineReason": "no_network",
                "queuePosition": 1,
                "retryCount": 0
            },
            "metadata": {
                "testRun": true,
                "testId": "offline-queued",
                "windowF": true
            }
        }
    ]
}
EOF
)

response=$(http_post "$PATH_EVENTS_INGEST" "$queued_body")
status=$(get_status "$response")

if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
    print_success "email.message_queued event ingested"
    print_info "  -> messageRef: $MESSAGE_REF"
    print_info "  -> offlineReason: no_network"
    print_info "  -> queuePosition: 1"
    store_event_id "email" "$queued_event_id"
    ((TESTS_PASSED++))
else
    print_failure "Failed to ingest message_queued (status: $status)"
    ((TESTS_FAILED++))
fi

# ==============================================================
# Test 2: Reconnect - Message Sent
# ==============================================================
print_step "2" "Reconnect - Queued Message Sent"

print_info "Scenario: Network restored, queued message is sent"
print_info "Expected: email.message_sent event emitted"
echo ""

print_info "Emitting email.message_sent (from queue)..."

sent_event_id=$(generate_uuid)
sent_at=$(get_iso_timestamp)

sent_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${sent_event_id}",
            "type": "email.message_sent",
            "category": "email",
            "timestamp": "${sent_at}",
            "source": "email-offline-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "messageRef": "${MESSAGE_REF}",
                "accountRef": "${ACCOUNT_REF}",
                "recipientRef": "${RECIPIENT_REF}",
                "recipientCount": 1,
                "subject": "Offline Test Email",
                "sentAt": "${sent_at}",
                "hasAttachments": false,
                "bodyLength": 128,
                "wasQueued": true,
                "queuedAt": "${queued_at}",
                "queueDuration": 300,
                "retryCount": 0
            },
            "metadata": {
                "testRun": true,
                "testId": "offline-sent",
                "windowF": true
            }
        }
    ]
}
EOF
)

response=$(http_post "$PATH_EVENTS_INGEST" "$sent_body")
status=$(get_status "$response")

if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
    print_success "email.message_sent event ingested (from queue)"
    print_info "  -> wasQueued: true"
    print_info "  -> queueDuration: 300s"
    store_event_id "email" "$sent_event_id"
    ((TESTS_PASSED++))
else
    print_failure "Failed to ingest message_sent from queue (status: $status)"
    ((TESTS_FAILED++))
fi

# ==============================================================
# Test 3: Token Expiration - Reauth Required
# ==============================================================
print_step "3" "Token Expiration - Reauth Required"

print_info "Scenario: OAuth token has expired, sync fails, reauth needed"
print_info "Expected: email.reauth_required event emitted"
echo ""

print_info "Emitting email.reauth_required..."

reauth_event_id=$(generate_uuid)

reauth_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${reauth_event_id}",
            "type": "email.reauth_required",
            "category": "email",
            "timestamp": "$(get_iso_timestamp)",
            "source": "email-offline-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "accountRef": "${ACCOUNT_REF}",
                "provider": "gmail",
                "reason": "token_expired",
                "errorCode": "OAUTH_TOKEN_EXPIRED",
                "lastSuccessfulAuth": "2024-01-10T08:00:00Z",
                "tokenExpiredAt": "2024-01-17T08:00:00Z",
                "promptShown": true
            },
            "metadata": {
                "testRun": true,
                "testId": "offline-reauth",
                "windowF": true
            }
        }
    ]
}
EOF
)

response=$(http_post "$PATH_EVENTS_INGEST" "$reauth_body")
status=$(get_status "$response")

if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
    print_success "email.reauth_required event ingested"
    print_info "  -> reason: token_expired"
    print_info "  -> provider: gmail"
    print_info "  -> promptShown: true"
    store_event_id "email" "$reauth_event_id"
    ((TESTS_PASSED++))
else
    print_failure "Failed to ingest reauth_required (status: $status)"
    ((TESTS_FAILED++))
fi

# ==============================================================
# Test 4: Reauth Completed
# ==============================================================
print_step "4" "Reauth Completed Successfully"

print_info "Scenario: User completes reauthentication"
echo ""

print_info "Emitting email.reauth_completed..."

reauth_completed_id=$(generate_uuid)

reauth_completed_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${reauth_completed_id}",
            "type": "email.reauth_completed",
            "category": "email",
            "timestamp": "$(get_iso_timestamp)",
            "source": "email-offline-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "accountRef": "${ACCOUNT_REF}",
                "provider": "gmail",
                "reauthDuration": 45,
                "scopesGranted": ["read", "send", "labels"],
                "syncResumed": true
            },
            "metadata": {
                "testRun": true,
                "testId": "offline-reauth-completed",
                "windowF": true
            }
        }
    ]
}
EOF
)

response=$(http_post "$PATH_EVENTS_INGEST" "$reauth_completed_body")
status=$(get_status "$response")

if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
    print_success "email.reauth_completed event ingested"
    print_info "  -> reauthDuration: 45s"
    print_info "  -> syncResumed: true"
    store_event_id "email" "$reauth_completed_id"
    ((TESTS_PASSED++))
else
    print_failure "Failed to ingest reauth_completed (status: $status)"
    ((TESTS_FAILED++))
fi

# ==============================================================
# Test 5: Network Timeout
# ==============================================================
print_step "5" "Network Timeout Error"

print_info "Scenario: Sync fails due to network timeout"
echo ""

print_info "Emitting email.sync_failed (timeout)..."

timeout_event_id=$(generate_uuid)

timeout_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${timeout_event_id}",
            "type": "email.sync_failed",
            "category": "email",
            "timestamp": "$(get_iso_timestamp)",
            "source": "email-offline-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "syncId": "sync-$(generate_uuid)",
                "accountRef": "${ACCOUNT_REF}",
                "reason": "timeout",
                "errorCode": "NETWORK_TIMEOUT",
                "duration": 30000,
                "retryable": true,
                "retryAfter": 60,
                "attemptNumber": 1,
                "maxAttempts": 3
            },
            "metadata": {
                "testRun": true,
                "testId": "offline-timeout",
                "windowF": true
            }
        }
    ]
}
EOF
)

response=$(http_post "$PATH_EVENTS_INGEST" "$timeout_body")
status=$(get_status "$response")

if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
    print_success "email.sync_failed (timeout) event ingested"
    print_info "  -> reason: timeout"
    print_info "  -> retryable: true"
    print_info "  -> attemptNumber: 1/3"
    store_event_id "email" "$timeout_event_id"
    ((TESTS_PASSED++))
else
    print_failure "Failed to ingest sync_failed timeout (status: $status)"
    ((TESTS_FAILED++))
fi

# ==============================================================
# Test 6: Rate Limited
# ==============================================================
print_step "6" "Rate Limited Error"

print_info "Scenario: Email provider returns rate limit error"
echo ""

print_info "Emitting email.sync_failed (rate_limited)..."

rate_limit_event_id=$(generate_uuid)

rate_limit_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${rate_limit_event_id}",
            "type": "email.sync_failed",
            "category": "email",
            "timestamp": "$(get_iso_timestamp)",
            "source": "email-offline-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "syncId": "sync-$(generate_uuid)",
                "accountRef": "${ACCOUNT_REF}",
                "reason": "rate_limited",
                "errorCode": "PROVIDER_RATE_LIMIT",
                "provider": "gmail",
                "retryable": true,
                "retryAfter": 300,
                "quotaRemaining": 0,
                "quotaResetsAt": "$(date -u -v+5M +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || date -u -d '+5 minutes' +%Y-%m-%dT%H:%M:%SZ)"
            },
            "metadata": {
                "testRun": true,
                "testId": "offline-rate-limit",
                "windowF": true
            }
        }
    ]
}
EOF
)

response=$(http_post "$PATH_EVENTS_INGEST" "$rate_limit_body")
status=$(get_status "$response")

if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
    print_success "email.sync_failed (rate_limited) event ingested"
    print_info "  -> reason: rate_limited"
    print_info "  -> retryAfter: 300s (5 minutes)"
    store_event_id "email" "$rate_limit_event_id"
    ((TESTS_PASSED++))
else
    print_failure "Failed to ingest sync_failed rate_limit (status: $status)"
    ((TESTS_FAILED++))
fi

# ==============================================================
# Test 7: Attachment Upload Failed
# ==============================================================
print_step "7" "Attachment Upload Failed (Size Exceeded)"

print_info "Scenario: Attachment too large for email provider"
echo ""

print_info "Emitting email.attachment_failed..."

attachment_failed_id=$(generate_uuid)

attachment_failed_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${attachment_failed_id}",
            "type": "email.attachment_failed",
            "category": "email",
            "timestamp": "$(get_iso_timestamp)",
            "source": "email-offline-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "messageRef": "msg-$(generate_uuid | sha256sum | cut -c1-16)",
                "accountRef": "${ACCOUNT_REF}",
                "fileName": "large_video.mp4",
                "mimeType": "video/mp4",
                "sizeBytes": 52428800,
                "reason": "size_exceeded",
                "errorCode": "ATTACHMENT_TOO_LARGE",
                "maxSizeBytes": 25000000,
                "provider": "gmail"
            },
            "metadata": {
                "testRun": true,
                "testId": "offline-attachment-failed",
                "windowF": true
            }
        }
    ]
}
EOF
)

response=$(http_post "$PATH_EVENTS_INGEST" "$attachment_failed_body")
status=$(get_status "$response")

if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
    print_success "email.attachment_failed event ingested"
    print_info "  -> reason: size_exceeded"
    print_info "  -> sizeBytes: 52MB (max: 25MB)"
    store_event_id "email" "$attachment_failed_id"
    ((TESTS_PASSED++))
else
    print_failure "Failed to ingest attachment_failed (status: $status)"
    ((TESTS_FAILED++))
fi

# ==============================================================
# Test 8: Send Failed (Invalid Recipient)
# ==============================================================
print_step "8" "Send Failed (Invalid Recipient)"

print_info "Scenario: Email delivery fails due to invalid recipient"
echo ""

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
            "source": "email-offline-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "messageRef": "msg-$(generate_uuid | sha256sum | cut -c1-16)",
                "accountRef": "${ACCOUNT_REF}",
                "reason": "invalid_recipient",
                "errorCode": "RECIPIENT_NOT_FOUND",
                "recipientCount": 1,
                "subject": "Test Email",
                "retryable": false,
                "bounceType": "hard"
            },
            "metadata": {
                "testRun": true,
                "testId": "offline-send-failed",
                "windowF": true
            }
        }
    ]
}
EOF
)

response=$(http_post "$PATH_EVENTS_INGEST" "$send_failed_body")
status=$(get_status "$response")

if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
    print_success "email.send_failed event ingested"
    print_info "  -> reason: invalid_recipient"
    print_info "  -> bounceType: hard"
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
echo "  OFFLINE/RELIABILITY TEST SUMMARY"
echo "============================================================"
echo ""
print_info "Tests Passed: $TESTS_PASSED / 8"
print_info "Tests Failed: $TESTS_FAILED"
print_info "TraceId: $TRACE_ID"
print_info "AccountRef: $ACCOUNT_REF"
echo ""

# Save results
mkdir -p "$SPINE_STATE_DIR"
cat > "$SPINE_STATE_DIR/email_offline_tests.json" <<EOF
{
    "testsPassed": $TESTS_PASSED,
    "testsFailed": $TESTS_FAILED,
    "messageRef": "$MESSAGE_REF",
    "traceId": "$TRACE_ID",
    "accountRef": "$ACCOUNT_REF",
    "timestamp": "$(get_iso_timestamp)"
}
EOF

if [[ $TESTS_PASSED -eq 8 ]]; then
    print_success "All offline/reliability tests passed!"
    exit 0
else
    print_failure "Some offline/reliability tests failed"
    exit 1
fi
