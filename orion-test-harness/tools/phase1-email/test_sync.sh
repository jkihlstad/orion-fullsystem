#!/bin/bash
#
# Email App - Inbox Sync Tests
# Tests sync lifecycle with counts only (no email bodies)
#
# Verifies:
# - email.sync_started event emitted
# - email.sync_completed event emitted with counts
# - NO full email bodies in payload (unless opted-in)
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/http.sh"
load_env

echo ""
echo "============================================================"
echo "  EMAIL APP - INBOX SYNC TESTS"
echo "============================================================"
echo ""

# Generate trace ID
SHORT_ID=$(generate_uuid | cut -c1-5)
TRACE_ID="email-sync-$(date +%Y%m%d)-${SHORT_ID}"
echo "TraceId: $TRACE_ID"
echo ""

# Track results
TESTS_PASSED=0
TESTS_FAILED=0
SAFETY_PASSED=0
SAFETY_FAILED=0

# Generate refs
ACCOUNT_REF="account-$(generate_uuid | sha256sum | cut -c1-16)"

# Safety check function - verify no email bodies
check_no_email_bodies() {
    local payload="$1"
    local context="$2"
    local has_violation=false

    # Check for email body patterns
    local body_patterns=(
        "emailBody"
        "messageBody"
        "htmlBody"
        "textBody"
        "emailContent"
        "messageContent"
        "bodyContent"
        "rawContent"
        "mimeContent"
    )

    for pattern in "${body_patterns[@]}"; do
        if echo "$payload" | grep -qi "$pattern"; then
            print_failure "[SAFETY VIOLATION] Found '$pattern' in $context!"
            has_violation=true
        fi
    done

    if $has_violation; then
        ((SAFETY_FAILED++))
        return 1
    else
        echo -e "\033[0;32m[SAFE]\033[0m No email bodies found in $context"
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
# Test 1: Full Sync
# ==============================================================
print_step "1" "Full Inbox Sync"

SYNC_ID_FULL="sync-full-$(generate_uuid)"

# Emit sync_started
print_info "Emitting email.sync_started (full sync)..."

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
            "source": "email-sync-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "syncId": "${SYNC_ID_FULL}",
                "accountRef": "${ACCOUNT_REF}",
                "syncType": "full",
                "folders": ["inbox", "sent", "drafts", "archive"],
                "triggerSource": "initial",
                "estimatedMessages": 500
            },
            "metadata": {
                "testRun": true,
                "testId": "sync-full-start",
                "windowF": true
            }
        }
    ]
}
EOF
)

check_no_email_bodies "$sync_started_body" "sync_started (full)"

response=$(http_post "$PATH_EVENTS_INGEST" "$sync_started_body")
status=$(get_status "$response")

if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
    print_success "email.sync_started event ingested (full sync)"
    store_event_id "email" "$sync_started_id"
else
    print_failure "Failed to ingest sync_started (status: $status)"
    ((TESTS_FAILED++))
fi

# Emit sync_completed with counts
print_info "Emitting email.sync_completed (full sync)..."

sync_completed_id=$(generate_uuid)
sync_completed_at=$(get_iso_timestamp)

# NOTE: Only counts, NO email bodies
sync_completed_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${sync_completed_id}",
            "type": "email.sync_completed",
            "category": "email",
            "timestamp": "${sync_completed_at}",
            "source": "email-sync-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "syncId": "${SYNC_ID_FULL}",
                "accountRef": "${ACCOUNT_REF}",
                "syncType": "full",
                "messagesReceived": 423,
                "messagesSent": 87,
                "newThreads": 156,
                "messagesDeleted": 12,
                "messagesArchived": 45,
                "duration": 15230,
                "status": "success",
                "folderCounts": {
                    "inbox": 280,
                    "sent": 87,
                    "drafts": 11,
                    "archive": 45
                }
            },
            "metadata": {
                "testRun": true,
                "testId": "sync-full-complete",
                "windowF": true
            }
        }
    ]
}
EOF
)

check_no_email_bodies "$sync_completed_body" "sync_completed (full)"

response=$(http_post "$PATH_EVENTS_INGEST" "$sync_completed_body")
status=$(get_status "$response")

if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
    print_success "email.sync_completed event ingested (full sync)"
    print_info "  -> messagesReceived: 423"
    print_info "  -> messagesSent: 87"
    print_info "  -> newThreads: 156"
    print_info "  -> duration: 15230ms"
    store_event_id "email" "$sync_completed_id"
    ((TESTS_PASSED++))
else
    print_failure "Failed to ingest sync_completed (status: $status)"
    ((TESTS_FAILED++))
fi

# ==============================================================
# Test 2: Incremental Sync
# ==============================================================
print_step "2" "Incremental Inbox Sync"

SYNC_ID_INCR="sync-incr-$(generate_uuid)"

# Emit sync_started
print_info "Emitting email.sync_started (incremental sync)..."

sync_incr_started_id=$(generate_uuid)

sync_incr_started_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${sync_incr_started_id}",
            "type": "email.sync_started",
            "category": "email",
            "timestamp": "$(get_iso_timestamp)",
            "source": "email-sync-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "syncId": "${SYNC_ID_INCR}",
                "accountRef": "${ACCOUNT_REF}",
                "syncType": "incremental",
                "folders": ["inbox"],
                "triggerSource": "push_notification",
                "lastSyncToken": "sync-token-abc123"
            },
            "metadata": {
                "testRun": true,
                "testId": "sync-incr-start",
                "windowF": true
            }
        }
    ]
}
EOF
)

check_no_email_bodies "$sync_incr_started_body" "sync_started (incremental)"

response=$(http_post "$PATH_EVENTS_INGEST" "$sync_incr_started_body")
status=$(get_status "$response")

if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
    print_success "email.sync_started event ingested (incremental sync)"
    store_event_id "email" "$sync_incr_started_id"
else
    print_failure "Failed to ingest sync_started incremental (status: $status)"
    ((TESTS_FAILED++))
fi

# Emit sync_completed
print_info "Emitting email.sync_completed (incremental sync)..."

sync_incr_completed_id=$(generate_uuid)

sync_incr_completed_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${sync_incr_completed_id}",
            "type": "email.sync_completed",
            "category": "email",
            "timestamp": "$(get_iso_timestamp)",
            "source": "email-sync-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "syncId": "${SYNC_ID_INCR}",
                "accountRef": "${ACCOUNT_REF}",
                "syncType": "incremental",
                "messagesReceived": 3,
                "messagesSent": 0,
                "newThreads": 2,
                "messagesDeleted": 0,
                "duration": 450,
                "status": "success",
                "folderCounts": {
                    "inbox": 3
                }
            },
            "metadata": {
                "testRun": true,
                "testId": "sync-incr-complete",
                "windowF": true
            }
        }
    ]
}
EOF
)

check_no_email_bodies "$sync_incr_completed_body" "sync_completed (incremental)"

response=$(http_post "$PATH_EVENTS_INGEST" "$sync_incr_completed_body")
status=$(get_status "$response")

if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
    print_success "email.sync_completed event ingested (incremental sync)"
    print_info "  -> messagesReceived: 3"
    print_info "  -> duration: 450ms"
    store_event_id "email" "$sync_incr_completed_id"
    ((TESTS_PASSED++))
else
    print_failure "Failed to ingest sync_completed incremental (status: $status)"
    ((TESTS_FAILED++))
fi

# ==============================================================
# Test 3: Sync Failed
# ==============================================================
print_step "3" "Sync Failure Handling"

SYNC_ID_FAIL="sync-fail-$(generate_uuid)"

print_info "Emitting email.sync_started (will fail)..."

sync_fail_started_id=$(generate_uuid)

sync_fail_started_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${sync_fail_started_id}",
            "type": "email.sync_started",
            "category": "email",
            "timestamp": "$(get_iso_timestamp)",
            "source": "email-sync-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "syncId": "${SYNC_ID_FAIL}",
                "accountRef": "${ACCOUNT_REF}",
                "syncType": "incremental",
                "folders": ["inbox"],
                "triggerSource": "manual"
            },
            "metadata": {
                "testRun": true,
                "testId": "sync-fail-start",
                "windowF": true
            }
        }
    ]
}
EOF
)

response=$(http_post "$PATH_EVENTS_INGEST" "$sync_fail_started_body")
status=$(get_status "$response")

if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
    store_event_id "email" "$sync_fail_started_id"
fi

# Emit sync_failed
print_info "Emitting email.sync_failed..."

sync_failed_id=$(generate_uuid)

sync_failed_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${sync_failed_id}",
            "type": "email.sync_failed",
            "category": "email",
            "timestamp": "$(get_iso_timestamp)",
            "source": "email-sync-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "syncId": "${SYNC_ID_FAIL}",
                "accountRef": "${ACCOUNT_REF}",
                "reason": "timeout",
                "errorCode": "SYNC_TIMEOUT",
                "duration": 30000,
                "retryable": true,
                "retryAfter": 60
            },
            "metadata": {
                "testRun": true,
                "testId": "sync-fail",
                "windowF": true
            }
        }
    ]
}
EOF
)

check_no_email_bodies "$sync_failed_body" "sync_failed"

response=$(http_post "$PATH_EVENTS_INGEST" "$sync_failed_body")
status=$(get_status "$response")

if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
    print_success "email.sync_failed event ingested"
    print_info "  -> reason: timeout"
    print_info "  -> retryable: true"
    store_event_id "email" "$sync_failed_id"
    ((TESTS_PASSED++))
else
    print_failure "Failed to ingest sync_failed (status: $status)"
    ((TESTS_FAILED++))
fi

# ==============================================================
# Summary
# ==============================================================
echo ""
echo "============================================================"
echo "  INBOX SYNC TEST SUMMARY"
echo "============================================================"
echo ""
print_info "Tests Passed: $TESTS_PASSED / 3"
print_info "Tests Failed: $TESTS_FAILED"
print_info "Safety Checks Passed: $SAFETY_PASSED"
print_info "Safety Checks Failed: $SAFETY_FAILED"
print_info "TraceId: $TRACE_ID"
print_info "AccountRef: $ACCOUNT_REF"
echo ""

# Save results
mkdir -p "$SPINE_STATE_DIR"
cat > "$SPINE_STATE_DIR/email_sync_tests.json" <<EOF
{
    "testsPassed": $TESTS_PASSED,
    "testsFailed": $TESTS_FAILED,
    "safetyPassed": $SAFETY_PASSED,
    "safetyFailed": $SAFETY_FAILED,
    "syncIdFull": "$SYNC_ID_FULL",
    "syncIdIncremental": "$SYNC_ID_INCR",
    "syncIdFailed": "$SYNC_ID_FAIL",
    "traceId": "$TRACE_ID",
    "accountRef": "$ACCOUNT_REF",
    "timestamp": "$(get_iso_timestamp)"
}
EOF

if [[ $TESTS_PASSED -eq 3 && $SAFETY_FAILED -eq 0 ]]; then
    print_success "All inbox sync tests passed!"
    echo -e "\033[0;32m[SAFE]\033[0m All safety checks passed - no email bodies in any payload"
    exit 0
else
    print_failure "Some inbox sync tests failed"
    if [[ $SAFETY_FAILED -gt 0 ]]; then
        print_failure "SAFETY VIOLATIONS DETECTED: $SAFETY_FAILED"
    fi
    exit 1
fi
