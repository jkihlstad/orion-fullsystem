#!/bin/bash
#
# Email App - Reschedule/Approval Flow Tests
# Tests requesting reschedule from email context and approval workflow
#
# Scenario: User requests to reschedule a meeting via email
#
# Verifies:
# - email.reschedule_request_sent event emitted
# - email.reschedule_request_approved event emitted
# - calendar.event_updated event emitted (cross-domain)
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/http.sh"
load_env

echo ""
echo "============================================================"
echo "  EMAIL APP - RESCHEDULE/APPROVAL FLOW TESTS"
echo "============================================================"
echo ""

# Generate trace ID
SHORT_ID=$(generate_uuid | cut -c1-5)
TRACE_ID="email-approval-$(date +%Y%m%d)-${SHORT_ID}"
echo "TraceId: $TRACE_ID"
echo ""

# Track results
TESTS_PASSED=0
TESTS_FAILED=0

# Generate refs
ACCOUNT_REF="account-$(generate_uuid | sha256sum | cut -c1-16)"
THREAD_REF="thread-$(generate_uuid | sha256sum | cut -c1-16)"
MESSAGE_REF="msg-$(generate_uuid | sha256sum | cut -c1-16)"
EVENT_REF="event-$(generate_uuid)"
REQUEST_ID="request-$(generate_uuid)"
RECIPIENT_REF="recipient-$(generate_uuid | sha256sum | cut -c1-16)"

# Check for JWT authentication
if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - cannot run authenticated tests"
    print_info "Set CLERK_JWT in tools/.env or tools/env.sh to enable tests"
    exit 1
fi

# ==============================================================
# Test 1: Reschedule Request Sent
# ==============================================================
print_step "1" "Send Reschedule Request from Email Context"

print_info "Scenario: User opens calendar invite email and requests reschedule"
echo ""

print_info "Emitting email.reschedule_request_sent..."

request_sent_id=$(generate_uuid)
original_time="2024-01-22T14:00:00Z"
proposed_time="2024-01-23T10:00:00Z"

request_sent_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${request_sent_id}",
            "type": "email.reschedule_request_sent",
            "category": "email",
            "timestamp": "$(get_iso_timestamp)",
            "source": "email-approval-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "requestId": "${REQUEST_ID}",
                "messageRef": "${MESSAGE_REF}",
                "threadRef": "${THREAD_REF}",
                "accountRef": "${ACCOUNT_REF}",
                "calendarEventRef": "${EVENT_REF}",
                "recipientRef": "${RECIPIENT_REF}",
                "originalTime": "${original_time}",
                "proposedTime": "${proposed_time}",
                "reason": "Conflict with another meeting",
                "eventTitle": "Project Review Meeting"
            },
            "metadata": {
                "testRun": true,
                "testId": "reschedule-request-sent",
                "windowF": true
            }
        }
    ]
}
EOF
)

response=$(http_post "$PATH_EVENTS_INGEST" "$request_sent_body")
status=$(get_status "$response")

if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
    print_success "email.reschedule_request_sent event ingested"
    print_info "  -> requestId: $REQUEST_ID"
    print_info "  -> originalTime: $original_time"
    print_info "  -> proposedTime: $proposed_time"
    print_info "  -> reason: 'Conflict with another meeting'"
    store_event_id "email" "$request_sent_id"
    ((TESTS_PASSED++))
else
    print_failure "Failed to ingest reschedule_request_sent (status: $status)"
    ((TESTS_FAILED++))
fi

# ==============================================================
# Test 2: Reschedule Request Approved
# ==============================================================
print_step "2" "Reschedule Request Approved"

print_info "Scenario: Meeting organizer approves the reschedule request"
echo ""

print_info "Emitting email.reschedule_request_approved..."

request_approved_id=$(generate_uuid)

request_approved_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${request_approved_id}",
            "type": "email.reschedule_request_approved",
            "category": "email",
            "timestamp": "$(get_iso_timestamp)",
            "source": "email-approval-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "requestId": "${REQUEST_ID}",
                "messageRef": "${MESSAGE_REF}",
                "threadRef": "${THREAD_REF}",
                "accountRef": "${ACCOUNT_REF}",
                "calendarEventRef": "${EVENT_REF}",
                "approverRef": "${RECIPIENT_REF}",
                "originalTime": "${original_time}",
                "newTime": "${proposed_time}",
                "eventTitle": "Project Review Meeting",
                "responseTime": 3600
            },
            "metadata": {
                "testRun": true,
                "testId": "reschedule-request-approved",
                "windowF": true
            }
        }
    ]
}
EOF
)

response=$(http_post "$PATH_EVENTS_INGEST" "$request_approved_body")
status=$(get_status "$response")

if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
    print_success "email.reschedule_request_approved event ingested"
    print_info "  -> requestId: $REQUEST_ID"
    print_info "  -> newTime: $proposed_time"
    print_info "  -> responseTime: 3600s (1 hour)"
    store_event_id "email" "$request_approved_id"
    ((TESTS_PASSED++))
else
    print_failure "Failed to ingest reschedule_request_approved (status: $status)"
    ((TESTS_FAILED++))
fi

# ==============================================================
# Test 3: Calendar Event Updated (Cross-Domain)
# ==============================================================
print_step "3" "Calendar Event Updated (Cross-Domain)"

print_info "Emitting calendar.event_updated (reflects reschedule)..."

calendar_updated_id=$(generate_uuid)

calendar_updated_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${calendar_updated_id}",
            "type": "calendar.event_updated",
            "category": "calendar",
            "timestamp": "$(get_iso_timestamp)",
            "source": "email-approval-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "eventRef": "${EVENT_REF}",
                "title": "Project Review Meeting",
                "previousStartTime": "${original_time}",
                "newStartTime": "${proposed_time}",
                "previousEndTime": "2024-01-22T15:00:00Z",
                "newEndTime": "2024-01-23T11:00:00Z",
                "updateType": "reschedule",
                "updatedBy": "approval_flow",
                "sourceRequestId": "${REQUEST_ID}",
                "notificationSent": true
            },
            "metadata": {
                "testRun": true,
                "testId": "calendar-event-updated",
                "windowF": true,
                "crossDomain": true
            }
        }
    ]
}
EOF
)

response=$(http_post "$PATH_EVENTS_INGEST" "$calendar_updated_body")
status=$(get_status "$response")

if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
    print_success "calendar.event_updated event ingested"
    print_info "  -> eventRef: $EVENT_REF"
    print_info "  -> updateType: reschedule"
    print_info "  -> sourceRequestId: $REQUEST_ID"
    store_event_id "calendar" "$calendar_updated_id"
    ((TESTS_PASSED++))
else
    print_failure "Failed to ingest calendar.event_updated (status: $status)"
    ((TESTS_FAILED++))
fi

# ==============================================================
# Test 4: Reschedule Request Declined
# ==============================================================
print_step "4" "Reschedule Request Declined"

REQUEST_ID_2="request-$(generate_uuid)"
MESSAGE_REF_2="msg-$(generate_uuid | sha256sum | cut -c1-16)"

print_info "Scenario: Meeting organizer declines reschedule request"
echo ""

# First send the request
request_sent_2_id=$(generate_uuid)

request_sent_2_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${request_sent_2_id}",
            "type": "email.reschedule_request_sent",
            "category": "email",
            "timestamp": "$(get_iso_timestamp)",
            "source": "email-approval-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "requestId": "${REQUEST_ID_2}",
                "messageRef": "${MESSAGE_REF_2}",
                "accountRef": "${ACCOUNT_REF}",
                "calendarEventRef": "event-declined-test",
                "originalTime": "2024-01-25T09:00:00Z",
                "proposedTime": "2024-01-26T14:00:00Z",
                "reason": "Personal conflict",
                "eventTitle": "Weekly Standup"
            },
            "metadata": {
                "testRun": true,
                "testId": "reschedule-request-sent-2",
                "windowF": true
            }
        }
    ]
}
EOF
)

http_post "$PATH_EVENTS_INGEST" "$request_sent_2_body" > /dev/null

# Now decline it
print_info "Emitting email.reschedule_request_declined..."

request_declined_id=$(generate_uuid)

request_declined_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${request_declined_id}",
            "type": "email.reschedule_request_declined",
            "category": "email",
            "timestamp": "$(get_iso_timestamp)",
            "source": "email-approval-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "requestId": "${REQUEST_ID_2}",
                "messageRef": "${MESSAGE_REF_2}",
                "accountRef": "${ACCOUNT_REF}",
                "calendarEventRef": "event-declined-test",
                "declineReason": "This is a mandatory standup",
                "alternativeProposed": false,
                "eventTitle": "Weekly Standup"
            },
            "metadata": {
                "testRun": true,
                "testId": "reschedule-request-declined",
                "windowF": true
            }
        }
    ]
}
EOF
)

response=$(http_post "$PATH_EVENTS_INGEST" "$request_declined_body")
status=$(get_status "$response")

if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
    print_success "email.reschedule_request_declined event ingested"
    print_info "  -> requestId: $REQUEST_ID_2"
    print_info "  -> declineReason: 'This is a mandatory standup'"
    store_event_id "email" "$request_declined_id"
    ((TESTS_PASSED++))
else
    print_failure "Failed to ingest reschedule_request_declined (status: $status)"
    ((TESTS_FAILED++))
fi

# ==============================================================
# Test 5: Approval Request with Counter-Proposal
# ==============================================================
print_step "5" "Counter-Proposal Flow"

REQUEST_ID_3="request-$(generate_uuid)"

print_info "Scenario: Organizer proposes alternative time instead of declining"
echo ""

print_info "Emitting email.reschedule_counter_proposed..."

counter_proposed_id=$(generate_uuid)
counter_time="2024-01-24T16:00:00Z"

counter_proposed_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${counter_proposed_id}",
            "type": "email.reschedule_counter_proposed",
            "category": "email",
            "timestamp": "$(get_iso_timestamp)",
            "source": "email-approval-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "originalRequestId": "${REQUEST_ID_3}",
                "newRequestId": "request-$(generate_uuid)",
                "accountRef": "${ACCOUNT_REF}",
                "calendarEventRef": "event-counter-test",
                "originalProposedTime": "2024-01-23T10:00:00Z",
                "counterProposedTime": "${counter_time}",
                "counterProposerRef": "${RECIPIENT_REF}",
                "message": "How about 4pm instead?",
                "eventTitle": "Design Review"
            },
            "metadata": {
                "testRun": true,
                "testId": "reschedule-counter-proposed",
                "windowF": true
            }
        }
    ]
}
EOF
)

response=$(http_post "$PATH_EVENTS_INGEST" "$counter_proposed_body")
status=$(get_status "$response")

if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
    print_success "email.reschedule_counter_proposed event ingested"
    print_info "  -> counterProposedTime: $counter_time"
    print_info "  -> message: 'How about 4pm instead?'"
    store_event_id "email" "$counter_proposed_id"
    ((TESTS_PASSED++))
else
    print_failure "Failed to ingest reschedule_counter_proposed (status: $status)"
    ((TESTS_FAILED++))
fi

# ==============================================================
# Summary
# ==============================================================
echo ""
echo "============================================================"
echo "  RESCHEDULE/APPROVAL FLOW TEST SUMMARY"
echo "============================================================"
echo ""
print_info "Tests Passed: $TESTS_PASSED / 5"
print_info "Tests Failed: $TESTS_FAILED"
print_info "TraceId: $TRACE_ID"
print_info "Primary RequestId: $REQUEST_ID"
print_info "CalendarEventRef: $EVENT_REF"
echo ""

# Save results
mkdir -p "$SPINE_STATE_DIR"
cat > "$SPINE_STATE_DIR/email_approval_flow_tests.json" <<EOF
{
    "testsPassed": $TESTS_PASSED,
    "testsFailed": $TESTS_FAILED,
    "requestId": "$REQUEST_ID",
    "eventRef": "$EVENT_REF",
    "messageRef": "$MESSAGE_REF",
    "threadRef": "$THREAD_REF",
    "traceId": "$TRACE_ID",
    "accountRef": "$ACCOUNT_REF",
    "timestamp": "$(get_iso_timestamp)"
}
EOF

if [[ $TESTS_PASSED -eq 5 ]]; then
    print_success "All reschedule/approval flow tests passed!"
    exit 0
else
    print_failure "Some reschedule/approval flow tests failed"
    exit 1
fi
