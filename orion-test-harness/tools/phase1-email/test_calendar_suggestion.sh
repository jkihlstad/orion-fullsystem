#!/bin/bash
#
# Email App - Calendar Suggestion Tests
# Tests AI-detected date/time in emails and calendar event creation
#
# Scenario: Email contains "Meeting tomorrow at 2pm"
#
# Verifies:
# - email.calendar_event_suggested event emitted
# - email.calendar_event_created_from_email event emitted
# - calendar.event_created event emitted (cross-domain)
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/http.sh"
load_env

echo ""
echo "============================================================"
echo "  EMAIL APP - CALENDAR SUGGESTION TESTS"
echo "============================================================"
echo ""

# Generate trace ID
SHORT_ID=$(generate_uuid | cut -c1-5)
TRACE_ID="email-calendar-$(date +%Y%m%d)-${SHORT_ID}"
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

# Check for JWT authentication
if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - cannot run authenticated tests"
    print_info "Set CLERK_JWT in tools/.env or tools/env.sh to enable tests"
    exit 1
fi

# ==============================================================
# Test 1: Calendar Event Suggested (AI Detection)
# ==============================================================
print_step "1" "Calendar Event Suggested (AI Detection)"

print_info "Scenario: User opens email with 'Meeting tomorrow at 2pm'"
print_info "AI detects date/time and suggests calendar event"
echo ""

print_info "Emitting email.calendar_event_suggested..."

suggestion_event_id=$(generate_uuid)
suggestion_timestamp=$(get_iso_timestamp)

# Calculate tomorrow at 2pm
tomorrow_date=$(date -v+1d +%Y-%m-%d 2>/dev/null || date -d "+1 day" +%Y-%m-%d)
suggested_time="${tomorrow_date}T14:00:00Z"

suggestion_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${suggestion_event_id}",
            "type": "email.calendar_event_suggested",
            "category": "email",
            "timestamp": "${suggestion_timestamp}",
            "source": "email-calendar-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "messageRef": "${MESSAGE_REF}",
                "threadRef": "${THREAD_REF}",
                "accountRef": "${ACCOUNT_REF}",
                "suggestedEvent": {
                    "title": "Meeting",
                    "startTime": "${suggested_time}",
                    "duration": 60,
                    "confidence": 0.92,
                    "detectedPhrase": "Meeting tomorrow at 2pm"
                },
                "aiModel": "date-extractor-v2",
                "suggestionId": "sugg-$(generate_uuid)"
            },
            "metadata": {
                "testRun": true,
                "testId": "calendar-suggested",
                "windowF": true
            }
        }
    ]
}
EOF
)

response=$(http_post "$PATH_EVENTS_INGEST" "$suggestion_body")
status=$(get_status "$response")

if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
    print_success "email.calendar_event_suggested event ingested"
    print_info "  -> detectedPhrase: 'Meeting tomorrow at 2pm'"
    print_info "  -> suggestedTime: $suggested_time"
    print_info "  -> confidence: 0.92"
    store_event_id "email" "$suggestion_event_id"
    ((TESTS_PASSED++))
else
    print_failure "Failed to ingest calendar_event_suggested (status: $status)"
    ((TESTS_FAILED++))
fi

# ==============================================================
# Test 2: User Taps "Create Calendar Event"
# ==============================================================
print_step "2" "User Creates Calendar Event from Email"

print_info "Scenario: User taps 'Create Calendar Event' button"
echo ""

print_info "Emitting email.calendar_event_created_from_email..."

created_from_email_id=$(generate_uuid)

created_from_email_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${created_from_email_id}",
            "type": "email.calendar_event_created_from_email",
            "category": "email",
            "timestamp": "$(get_iso_timestamp)",
            "source": "email-calendar-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "messageRef": "${MESSAGE_REF}",
                "threadRef": "${THREAD_REF}",
                "accountRef": "${ACCOUNT_REF}",
                "calendarEventRef": "${EVENT_REF}",
                "eventTitle": "Meeting",
                "eventStartTime": "${suggested_time}",
                "eventDuration": 60,
                "creationSource": "ai_suggestion",
                "userModified": false
            },
            "metadata": {
                "testRun": true,
                "testId": "calendar-created-from-email",
                "windowF": true
            }
        }
    ]
}
EOF
)

response=$(http_post "$PATH_EVENTS_INGEST" "$created_from_email_body")
status=$(get_status "$response")

if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
    print_success "email.calendar_event_created_from_email event ingested"
    print_info "  -> calendarEventRef: $EVENT_REF"
    print_info "  -> creationSource: ai_suggestion"
    store_event_id "email" "$created_from_email_id"
    ((TESTS_PASSED++))
else
    print_failure "Failed to ingest calendar_event_created_from_email (status: $status)"
    ((TESTS_FAILED++))
fi

# ==============================================================
# Test 3: Corresponding Calendar Event Created
# ==============================================================
print_step "3" "Calendar Event Created (Cross-Domain)"

print_info "Emitting calendar.event_created (cross-domain event)..."

calendar_event_id=$(generate_uuid)

calendar_event_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${calendar_event_id}",
            "type": "calendar.event_created",
            "category": "calendar",
            "timestamp": "$(get_iso_timestamp)",
            "source": "email-calendar-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "eventRef": "${EVENT_REF}",
                "title": "Meeting",
                "startTime": "${suggested_time}",
                "endTime": "${tomorrow_date}T15:00:00Z",
                "duration": 60,
                "isAllDay": false,
                "hasReminder": true,
                "reminderMinutes": 15,
                "createdFrom": "email",
                "sourceMessageRef": "${MESSAGE_REF}",
                "attendeeCount": 0
            },
            "metadata": {
                "testRun": true,
                "testId": "calendar-event-created",
                "windowF": true,
                "crossDomain": true
            }
        }
    ]
}
EOF
)

response=$(http_post "$PATH_EVENTS_INGEST" "$calendar_event_body")
status=$(get_status "$response")

if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
    print_success "calendar.event_created event ingested"
    print_info "  -> eventRef: $EVENT_REF"
    print_info "  -> createdFrom: email"
    print_info "  -> sourceMessageRef: $MESSAGE_REF"
    store_event_id "calendar" "$calendar_event_id"
    ((TESTS_PASSED++))
else
    print_failure "Failed to ingest calendar.event_created (status: $status)"
    ((TESTS_FAILED++))
fi

# ==============================================================
# Test 4: Multiple Date/Time Suggestions
# ==============================================================
print_step "4" "Multiple Date/Time Suggestions"

print_info "Scenario: Email contains multiple dates: 'Let's meet Monday at 10am or Tuesday at 3pm'"
echo ""

MESSAGE_REF_2="msg-$(generate_uuid | sha256sum | cut -c1-16)"
multi_suggestion_id=$(generate_uuid)

multi_suggestion_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${multi_suggestion_id}",
            "type": "email.calendar_event_suggested",
            "category": "email",
            "timestamp": "$(get_iso_timestamp)",
            "source": "email-calendar-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "messageRef": "${MESSAGE_REF_2}",
                "accountRef": "${ACCOUNT_REF}",
                "suggestedEvents": [
                    {
                        "title": "Meeting Option 1",
                        "startTime": "2024-01-22T10:00:00Z",
                        "duration": 60,
                        "confidence": 0.88,
                        "detectedPhrase": "Monday at 10am"
                    },
                    {
                        "title": "Meeting Option 2",
                        "startTime": "2024-01-23T15:00:00Z",
                        "duration": 60,
                        "confidence": 0.85,
                        "detectedPhrase": "Tuesday at 3pm"
                    }
                ],
                "suggestionCount": 2,
                "aiModel": "date-extractor-v2"
            },
            "metadata": {
                "testRun": true,
                "testId": "calendar-multi-suggested",
                "windowF": true
            }
        }
    ]
}
EOF
)

response=$(http_post "$PATH_EVENTS_INGEST" "$multi_suggestion_body")
status=$(get_status "$response")

if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
    print_success "email.calendar_event_suggested (multiple) event ingested"
    print_info "  -> suggestionCount: 2"
    print_info "  -> Option 1: 'Monday at 10am'"
    print_info "  -> Option 2: 'Tuesday at 3pm'"
    store_event_id "email" "$multi_suggestion_id"
    ((TESTS_PASSED++))
else
    print_failure "Failed to ingest multi calendar_event_suggested (status: $status)"
    ((TESTS_FAILED++))
fi

# ==============================================================
# Test 5: Suggestion Dismissed
# ==============================================================
print_step "5" "Suggestion Dismissed"

print_info "Scenario: User dismisses the calendar suggestion"
echo ""

dismissed_id=$(generate_uuid)

dismissed_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${dismissed_id}",
            "type": "email.calendar_suggestion_dismissed",
            "category": "email",
            "timestamp": "$(get_iso_timestamp)",
            "source": "email-calendar-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "messageRef": "${MESSAGE_REF_2}",
                "accountRef": "${ACCOUNT_REF}",
                "suggestionId": "sugg-$(generate_uuid)",
                "dismissReason": "not_relevant",
                "suggestedTitle": "Meeting Option 1"
            },
            "metadata": {
                "testRun": true,
                "testId": "calendar-suggestion-dismissed",
                "windowF": true
            }
        }
    ]
}
EOF
)

response=$(http_post "$PATH_EVENTS_INGEST" "$dismissed_body")
status=$(get_status "$response")

if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
    print_success "email.calendar_suggestion_dismissed event ingested"
    print_info "  -> dismissReason: not_relevant"
    store_event_id "email" "$dismissed_id"
    ((TESTS_PASSED++))
else
    print_failure "Failed to ingest calendar_suggestion_dismissed (status: $status)"
    ((TESTS_FAILED++))
fi

# ==============================================================
# Summary
# ==============================================================
echo ""
echo "============================================================"
echo "  CALENDAR SUGGESTION TEST SUMMARY"
echo "============================================================"
echo ""
print_info "Tests Passed: $TESTS_PASSED / 5"
print_info "Tests Failed: $TESTS_FAILED"
print_info "TraceId: $TRACE_ID"
print_info "CalendarEventRef: $EVENT_REF"
echo ""

# Save results
mkdir -p "$SPINE_STATE_DIR"
cat > "$SPINE_STATE_DIR/email_calendar_tests.json" <<EOF
{
    "testsPassed": $TESTS_PASSED,
    "testsFailed": $TESTS_FAILED,
    "eventRef": "$EVENT_REF",
    "messageRef": "$MESSAGE_REF",
    "threadRef": "$THREAD_REF",
    "traceId": "$TRACE_ID",
    "accountRef": "$ACCOUNT_REF",
    "timestamp": "$(get_iso_timestamp)"
}
EOF

if [[ $TESTS_PASSED -eq 5 ]]; then
    print_success "All calendar suggestion tests passed!"
    exit 0
else
    print_failure "Some calendar suggestion tests failed"
    exit 1
fi
