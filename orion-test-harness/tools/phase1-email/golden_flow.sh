#!/bin/bash
#
# Email App Window F Golden Flow Test
# Tests: EM-1 through EM-5
#
# EM-1: Launch + session (session_started)
# EM-2: Connect email account (account_connected with provider, accountRef)
# EM-3: Initial inbox sync (sync_started, sync_completed with counts)
# EM-4: Open a thread (thread_opened with threadRef)
# EM-5: Send an email (message_sent with recipientRef + subject)
#
# TraceId format: email-test-YYYYMMDD-<short>
# Safety: NO OAuth tokens, NO full email bodies
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/http.sh"
load_env

echo ""
echo "============================================================"
echo "  EMAIL APP - WINDOW F GOLDEN FLOW TEST"
echo "============================================================"
echo ""

# Generate trace ID for this test run (format: email-test-YYYYMMDD-<short>)
SHORT_ID=$(generate_uuid | cut -c1-5)
TRACE_ID="email-test-$(date +%Y%m%d)-${SHORT_ID}"
echo "TraceId: $TRACE_ID"
echo ""

# Track results
TESTS_PASSED=0
TESTS_FAILED=0
TOTAL_EVENTS=0
SAFETY_PASSED=0
SAFETY_FAILED=0

# Generate IDs for use across tests (using refs/hashes, not plain values)
SESSION_ID="session-$(generate_uuid)"
ACCOUNT_REF="account-$(generate_uuid | sha256sum | cut -c1-16)"
SYNC_ID="sync-$(generate_uuid)"
THREAD_REF="thread-$(generate_uuid | sha256sum | cut -c1-16)"
MESSAGE_REF="msg-$(generate_uuid | sha256sum | cut -c1-16)"
RECIPIENT_REF="recipient-$(generate_uuid | sha256sum | cut -c1-16)"

# Safety check function - verify no OAuth tokens or email bodies
check_payload_safety() {
    local payload="$1"
    local context="$2"
    local is_safe=true

    # Check for OAuth tokens
    if echo "$payload" | grep -qi "accessToken\|refreshToken\|oauthToken\|bearer"; then
        print_failure "[SAFETY] OAuth token found in $context payload!"
        is_safe=false
        ((SAFETY_FAILED++))
    fi

    # Check for email bodies
    if echo "$payload" | grep -qi "emailBody\|messageBody\|htmlBody\|textBody\|emailContent"; then
        print_failure "[SAFETY] Email body found in $context payload!"
        is_safe=false
        ((SAFETY_FAILED++))
    fi

    if $is_safe; then
        echo -e "\033[0;32m[SAFE]\033[0m No OAuth tokens or email bodies in $context payload"
        ((SAFETY_PASSED++))
    fi

    return 0
}

# ==============================================================
# EM-1: Launch + Session (session_started)
# ==============================================================
print_step "EM-1" "Launch + Session (email.session_started)"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - cannot run authenticated tests"
    print_info "Set CLERK_JWT in tools/.env or tools/env.sh to enable auth tests"
    ((TESTS_FAILED++))
else
    print_info "Emitting email.session_started event..."

    session_event_id=$(generate_uuid)
    timestamp=$(get_iso_timestamp)

    session_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${session_event_id}",
            "type": "email.session_started",
            "category": "email",
            "timestamp": "${timestamp}",
            "source": "email-windowf-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "sessionId": "${SESSION_ID}",
                "deviceId": "test-device-001",
                "platform": "macos",
                "appVersion": "1.0.0"
            },
            "metadata": {
                "testRun": true,
                "testId": "EM-1",
                "windowF": true
            }
        }
    ]
}
EOF
    )

    # Safety check before sending
    check_payload_safety "$session_body" "EM-1"

    response=$(http_post "$PATH_EVENTS_INGEST" "$session_body")
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
        print_success "email.session_started event ingested (ID: $session_event_id)"
        print_info "  -> sessionId: $SESSION_ID"
        store_event_id "email" "$session_event_id"
        ((TESTS_PASSED++))
        ((TOTAL_EVENTS++))
    else
        print_failure "Failed to ingest session_started event (status: $status)"
        ((TESTS_FAILED++))
    fi
fi

# ==============================================================
# EM-2: Connect Email Account (account_connected)
# ==============================================================
print_step "EM-2" "Connect Email Account (email.account_connected)"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - skipping account connect test"
    ((TESTS_FAILED++))
else
    print_info "Emitting email.account_connected event..."

    account_event_id=$(generate_uuid)
    connected_at=$(get_iso_timestamp)

    # NOTE: Using accountRef (hashed) instead of plain email address
    # NOTE: NO OAuth tokens in this payload
    account_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${account_event_id}",
            "type": "email.account_connected",
            "category": "email",
            "timestamp": "${connected_at}",
            "source": "email-windowf-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "accountRef": "${ACCOUNT_REF}",
                "provider": "gmail",
                "connectedAt": "${connected_at}",
                "scopes": ["read", "send", "labels"],
                "syncEnabled": true
            },
            "metadata": {
                "testRun": true,
                "testId": "EM-2",
                "windowF": true
            }
        }
    ]
}
EOF
    )

    # Safety check before sending
    check_payload_safety "$account_body" "EM-2"

    response=$(http_post "$PATH_EVENTS_INGEST" "$account_body")
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
        print_success "email.account_connected event ingested (ID: $account_event_id)"
        print_info "  -> provider: gmail"
        print_info "  -> accountRef: $ACCOUNT_REF"
        store_event_id "email" "$account_event_id"
        ((TESTS_PASSED++))
        ((TOTAL_EVENTS++))
    else
        print_failure "Failed to ingest account_connected event (status: $status)"
        ((TESTS_FAILED++))
    fi
fi

# ==============================================================
# EM-3: Initial Inbox Sync (sync_started + sync_completed)
# ==============================================================
print_step "EM-3" "Initial Inbox Sync (email.sync_started + email.sync_completed)"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - skipping sync test"
    ((TESTS_FAILED++))
else
    # Emit sync_started
    print_info "Emitting email.sync_started event..."

    sync_started_id=$(generate_uuid)
    sync_timestamp=$(get_iso_timestamp)

    sync_started_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${sync_started_id}",
            "type": "email.sync_started",
            "category": "email",
            "timestamp": "${sync_timestamp}",
            "source": "email-windowf-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "syncId": "${SYNC_ID}",
                "accountRef": "${ACCOUNT_REF}",
                "syncType": "full",
                "folders": ["inbox", "sent", "drafts"],
                "triggerSource": "initial"
            },
            "metadata": {
                "testRun": true,
                "testId": "EM-3-start",
                "windowF": true
            }
        }
    ]
}
EOF
    )

    # Safety check
    check_payload_safety "$sync_started_body" "EM-3-start"

    response=$(http_post "$PATH_EVENTS_INGEST" "$sync_started_body")
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
        print_success "email.sync_started event ingested (ID: $sync_started_id)"
        store_event_id "email" "$sync_started_id"
        ((TOTAL_EVENTS++))
    else
        print_failure "Failed to ingest sync_started event (status: $status)"
        ((TESTS_FAILED++))
    fi

    # Emit sync_completed with counts (NO email bodies)
    print_info "Emitting email.sync_completed event..."

    sync_completed_id=$(generate_uuid)
    sync_completed_at=$(get_iso_timestamp)

    sync_completed_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${sync_completed_id}",
            "type": "email.sync_completed",
            "category": "email",
            "timestamp": "${sync_completed_at}",
            "source": "email-windowf-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "syncId": "${SYNC_ID}",
                "accountRef": "${ACCOUNT_REF}",
                "messagesReceived": 42,
                "messagesSent": 5,
                "newThreads": 15,
                "messagesDeleted": 0,
                "duration": 3500,
                "status": "success",
                "folderCounts": {
                    "inbox": 30,
                    "sent": 10,
                    "drafts": 7
                }
            },
            "metadata": {
                "testRun": true,
                "testId": "EM-3-complete",
                "windowF": true
            }
        }
    ]
}
EOF
    )

    # Safety check
    check_payload_safety "$sync_completed_body" "EM-3-complete"

    response=$(http_post "$PATH_EVENTS_INGEST" "$sync_completed_body")
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
        print_success "email.sync_completed event ingested (ID: $sync_completed_id)"
        print_info "  -> messagesReceived: 42"
        print_info "  -> messagesSent: 5"
        print_info "  -> newThreads: 15"
        store_event_id "email" "$sync_completed_id"
        ((TESTS_PASSED++))
        ((TOTAL_EVENTS++))
    else
        print_failure "Failed to ingest sync_completed event (status: $status)"
        ((TESTS_FAILED++))
    fi
fi

# ==============================================================
# EM-4: Open a Thread (thread_opened)
# ==============================================================
print_step "EM-4" "Open a Thread (email.thread_opened)"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - skipping thread test"
    ((TESTS_FAILED++))
else
    print_info "Emitting email.thread_opened event..."

    thread_event_id=$(generate_uuid)
    thread_timestamp=$(get_iso_timestamp)

    thread_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${thread_event_id}",
            "type": "email.thread_opened",
            "category": "email",
            "timestamp": "${thread_timestamp}",
            "source": "email-windowf-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "threadRef": "${THREAD_REF}",
                "accountRef": "${ACCOUNT_REF}",
                "messageCount": 3,
                "hasAttachments": true,
                "isUnread": false
            },
            "metadata": {
                "testRun": true,
                "testId": "EM-4",
                "windowF": true
            }
        }
    ]
}
EOF
    )

    # Safety check
    check_payload_safety "$thread_body" "EM-4"

    response=$(http_post "$PATH_EVENTS_INGEST" "$thread_body")
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
        print_success "email.thread_opened event ingested (ID: $thread_event_id)"
        print_info "  -> threadRef: $THREAD_REF"
        store_event_id "email" "$thread_event_id"
        ((TESTS_PASSED++))
        ((TOTAL_EVENTS++))
    else
        print_failure "Failed to ingest thread_opened event (status: $status)"
        ((TESTS_FAILED++))
    fi
fi

# ==============================================================
# EM-5: Send an Email (message_sent)
# ==============================================================
print_step "EM-5" "Send an Email (email.message_sent)"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - skipping send test"
    ((TESTS_FAILED++))
else
    print_info "Emitting email.message_sent event..."

    message_event_id=$(generate_uuid)
    sent_at=$(get_iso_timestamp)

    # NOTE: Using recipientRef (hashed) instead of plain email
    # NOTE: Subject is included (first 50 chars per spec)
    # NOTE: NO email body content
    message_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${message_event_id}",
            "type": "email.message_sent",
            "category": "email",
            "timestamp": "${sent_at}",
            "source": "email-windowf-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "messageRef": "${MESSAGE_REF}",
                "accountRef": "${ACCOUNT_REF}",
                "recipientRef": "${RECIPIENT_REF}",
                "recipientCount": 1,
                "subject": "Window F Test Email",
                "sentAt": "${sent_at}",
                "hasAttachments": false,
                "bodyLength": 256
            },
            "metadata": {
                "testRun": true,
                "testId": "EM-5",
                "windowF": true
            }
        }
    ]
}
EOF
    )

    # Safety check
    check_payload_safety "$message_body" "EM-5"

    response=$(http_post "$PATH_EVENTS_INGEST" "$message_body")
    status=$(get_status "$response")

    if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
        print_success "email.message_sent event ingested (ID: $message_event_id)"
        print_info "  -> recipientRef: $RECIPIENT_REF"
        print_info "  -> subject: 'Window F Test Email'"
        store_event_id "email" "$message_event_id"
        ((TESTS_PASSED++))
        ((TOTAL_EVENTS++))
    else
        print_failure "Failed to ingest message_sent event (status: $status)"
        ((TESTS_FAILED++))
    fi
fi

# ==============================================================
# Summary
# ==============================================================
echo ""
echo "============================================================"
echo "  WINDOW F GOLDEN FLOW TEST SUMMARY"
echo "============================================================"
echo ""
print_info "Tests Passed: $TESTS_PASSED / 5"
print_info "Total Events Ingested: $TOTAL_EVENTS / 6"
print_info "Safety Checks Passed: $SAFETY_PASSED"
print_info "Safety Checks Failed: $SAFETY_FAILED"
print_info "TraceId: $TRACE_ID"
print_info "AccountRef: $ACCOUNT_REF"
echo ""

# Save results
mkdir -p "$SPINE_STATE_DIR"
cat > "$SPINE_STATE_DIR/windowf_email_golden_flow.json" <<EOF
{
    "testsPassed": $TESTS_PASSED,
    "testsFailed": $TESTS_FAILED,
    "totalEvents": $TOTAL_EVENTS,
    "expectedEvents": 6,
    "safetyPassed": $SAFETY_PASSED,
    "safetyFailed": $SAFETY_FAILED,
    "traceId": "$TRACE_ID",
    "accountRef": "$ACCOUNT_REF",
    "sessionId": "$SESSION_ID",
    "syncId": "$SYNC_ID",
    "threadRef": "$THREAD_REF",
    "messageRef": "$MESSAGE_REF",
    "recipientRef": "$RECIPIENT_REF",
    "timestamp": "$(get_iso_timestamp)"
}
EOF

if [[ $TESTS_PASSED -eq 5 && $TOTAL_EVENTS -eq 6 && $SAFETY_FAILED -eq 0 ]]; then
    print_success "All Window F golden flow tests passed!"
    echo -e "\033[0;32m[SAFE]\033[0m All safety checks passed - no OAuth tokens or email bodies"
    exit 0
else
    print_failure "Some Window F golden flow tests failed"
    if [[ $SAFETY_FAILED -gt 0 ]]; then
        print_failure "SAFETY VIOLATIONS DETECTED: $SAFETY_FAILED"
    fi
    exit 1
fi
