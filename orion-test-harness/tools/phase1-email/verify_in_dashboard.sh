#!/bin/bash
#
# Email App - Dashboard Verification (Window F Complete)
# Verifies all email events in dashboard with safety checks
#
# Verifications:
# - Filter email.* events
# - Verify all event types present (EM-1 through EM-5)
# - Verify payloads are redacted/safe (no OAuth tokens, no bodies)
# - Brain query examples
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/http.sh"
load_env

echo ""
echo "============================================================"
echo "  EMAIL APP - WINDOW F DASHBOARD VERIFICATION"
echo "============================================================"
echo ""

# Track verification results
VERIFIED=0
MISSING=0
SAFETY_PASSED=0
SAFETY_FAILED=0

# Expected event types for Window F Golden Flow
declare -A GOLDEN_FLOW_EVENTS=(
    ["email.session_started"]=1
    ["email.account_connected"]=1
    ["email.sync_started"]=1
    ["email.sync_completed"]=1
    ["email.thread_opened"]=1
    ["email.message_sent"]=1
)

# Additional feature event types
declare -A FEATURE_EVENTS=(
    ["email.attachment_uploaded"]=0
    ["email.calendar_event_suggested"]=0
    ["email.calendar_event_created_from_email"]=0
    ["email.reschedule_request_sent"]=0
    ["email.reschedule_request_approved"]=0
)

# Reliability event types
declare -A RELIABILITY_EVENTS=(
    ["email.message_queued"]=0
    ["email.reauth_required"]=0
    ["email.sync_failed"]=0
    ["email.send_failed"]=0
    ["email.attachment_failed"]=0
)

# Forbidden patterns (safety check)
FORBIDDEN_PATTERNS=(
    "accessToken"
    "access_token"
    "refreshToken"
    "refresh_token"
    "oauthToken"
    "oauth_token"
    "emailBody"
    "messageBody"
    "htmlBody"
    "textBody"
    "emailContent"
    "bodyContent"
)

# ==============================================================
# Fetch Email Events
# ==============================================================
print_step "1" "Fetching email.* events from dashboard"

if [[ -z "${ADMIN_API_KEY:-}" ]]; then
    print_info "ADMIN_API_KEY not set - using standard events list endpoint"
    response=$(http_get "${PATH_EVENTS_LIST}?category=email&limit=100" 2>/dev/null || echo '{"events":[]}')
else
    print_info "Using admin endpoint for event retrieval"
    response=$(http_admin_get "${PATH_ADMIN_RECENT}?category=email&limit=100" 2>/dev/null || echo '{"events":[]}')
fi

status=$(get_status "$response")
body=$(get_body "$response")

if [[ "$status" != "200" ]]; then
    print_failure "Failed to fetch events (status: $status)"
    echo "Response: $body"
    exit 1
fi

events_json="$body"
total_events=$(echo "$events_json" | jq -r '.events | length' 2>/dev/null || echo "0")

print_success "Found $total_events email events"
echo ""

# ==============================================================
# Verify Golden Flow Events (EM-1 through EM-5)
# ==============================================================
print_step "2" "Verifying Golden Flow Events (EM-1 through EM-5)"

echo ""
echo "Required events for Window F Golden Flow:"
echo ""

for event_type in "${!GOLDEN_FLOW_EVENTS[@]}"; do
    expected_count="${GOLDEN_FLOW_EVENTS[$event_type]}"
    actual_count=$(echo "$events_json" | jq -r "[.events[] | select(.type == \"$event_type\")] | length" 2>/dev/null || echo "0")

    if [[ "$actual_count" -ge "$expected_count" ]]; then
        print_success "$event_type: $actual_count (required >= $expected_count)"
        ((VERIFIED++))

        # Show key fields for each event type
        case "$event_type" in
            "email.session_started")
                session_id=$(echo "$events_json" | jq -r ".events[] | select(.type == \"$event_type\") | .data.sessionId" 2>/dev/null | head -1)
                [[ -n "$session_id" && "$session_id" != "null" ]] && print_info "  -> sessionId: $session_id"
                ;;
            "email.account_connected")
                account_ref=$(echo "$events_json" | jq -r ".events[] | select(.type == \"$event_type\") | .data.accountRef // .data.accountId" 2>/dev/null | head -1)
                provider=$(echo "$events_json" | jq -r ".events[] | select(.type == \"$event_type\") | .data.provider" 2>/dev/null | head -1)
                [[ -n "$account_ref" && "$account_ref" != "null" ]] && print_info "  -> accountRef: $account_ref"
                [[ -n "$provider" && "$provider" != "null" ]] && print_info "  -> provider: $provider"
                ;;
            "email.sync_completed")
                sync_id=$(echo "$events_json" | jq -r ".events[] | select(.type == \"$event_type\") | .data.syncId" 2>/dev/null | head -1)
                received=$(echo "$events_json" | jq -r ".events[] | select(.type == \"$event_type\") | .data.messagesReceived" 2>/dev/null | head -1)
                sent=$(echo "$events_json" | jq -r ".events[] | select(.type == \"$event_type\") | .data.messagesSent" 2>/dev/null | head -1)
                [[ -n "$sync_id" && "$sync_id" != "null" ]] && print_info "  -> syncId: $sync_id"
                [[ -n "$received" && "$received" != "null" ]] && print_info "  -> messagesReceived: $received"
                [[ -n "$sent" && "$sent" != "null" ]] && print_info "  -> messagesSent: $sent"
                ;;
            "email.thread_opened")
                thread_ref=$(echo "$events_json" | jq -r ".events[] | select(.type == \"$event_type\") | .data.threadRef" 2>/dev/null | head -1)
                [[ -n "$thread_ref" && "$thread_ref" != "null" ]] && print_info "  -> threadRef: $thread_ref"
                ;;
            "email.message_sent")
                message_ref=$(echo "$events_json" | jq -r ".events[] | select(.type == \"$event_type\") | .data.messageRef // .data.messageId" 2>/dev/null | head -1)
                recipient_ref=$(echo "$events_json" | jq -r ".events[] | select(.type == \"$event_type\") | .data.recipientRef" 2>/dev/null | head -1)
                subject=$(echo "$events_json" | jq -r ".events[] | select(.type == \"$event_type\") | .data.subject" 2>/dev/null | head -1)
                [[ -n "$message_ref" && "$message_ref" != "null" ]] && print_info "  -> messageRef: $message_ref"
                [[ -n "$recipient_ref" && "$recipient_ref" != "null" ]] && print_info "  -> recipientRef: $recipient_ref"
                [[ -n "$subject" && "$subject" != "null" ]] && print_info "  -> subject: '$subject'"
                ;;
        esac
    else
        print_failure "$event_type: $actual_count (required >= $expected_count)"
        ((MISSING++))
    fi
done

# ==============================================================
# Verify Feature Events (Optional)
# ==============================================================
print_step "3" "Checking Feature Events (Optional)"

echo ""
echo "Feature events detected:"
echo ""

for event_type in "${!FEATURE_EVENTS[@]}"; do
    actual_count=$(echo "$events_json" | jq -r "[.events[] | select(.type == \"$event_type\")] | length" 2>/dev/null || echo "0")

    if [[ "$actual_count" -gt 0 ]]; then
        print_success "$event_type: $actual_count found"
    else
        print_info "$event_type: not found (optional)"
    fi
done

# ==============================================================
# Verify Reliability Events (Optional)
# ==============================================================
print_step "4" "Checking Reliability Events (Optional)"

echo ""
echo "Reliability/error events detected:"
echo ""

for event_type in "${!RELIABILITY_EVENTS[@]}"; do
    actual_count=$(echo "$events_json" | jq -r "[.events[] | select(.type == \"$event_type\")] | length" 2>/dev/null || echo "0")

    if [[ "$actual_count" -gt 0 ]]; then
        print_info "$event_type: $actual_count found"
    fi
done

# ==============================================================
# Safety Verification (NO OAuth tokens, NO email bodies)
# ==============================================================
print_step "5" "Safety Verification (Payload Redaction)"

echo ""
echo "Checking for forbidden content in payloads..."
echo ""

# Get all events as raw JSON string for pattern matching
all_events_raw=$(echo "$events_json" | jq -c '.events[]' 2>/dev/null || echo "")

safety_violations=0
for pattern in "${FORBIDDEN_PATTERNS[@]}"; do
    if echo "$all_events_raw" | grep -qi "$pattern"; then
        print_failure "[SAFETY VIOLATION] Found '$pattern' in event payloads!"
        ((safety_violations++))
        ((SAFETY_FAILED++))
    fi
done

if [[ $safety_violations -eq 0 ]]; then
    print_success "No forbidden patterns found in payloads"
    echo -e "\033[0;32m[SAFE]\033[0m All payloads are properly redacted"
    ((SAFETY_PASSED++))
else
    print_failure "Found $safety_violations safety violations!"
fi

# ==============================================================
# TraceId Consistency
# ==============================================================
print_step "6" "TraceId Consistency Check"

echo ""

trace_ids=$(echo "$events_json" | jq -r '.events[].traceId' 2>/dev/null | sort | uniq -c | sort -rn | head -10 || echo "")

if [[ -n "$trace_ids" ]]; then
    echo "TraceId distribution (top 10):"
    echo "$trace_ids" | while read -r count tid; do
        if [[ -n "$tid" && "$tid" != "null" ]]; then
            echo "  $count events: $tid"
        fi
    done
else
    print_info "No traceId found on events"
fi

# ==============================================================
# Brain Query Examples
# ==============================================================
print_step "7" "Brain Query Examples"

echo ""
echo "Test these queries in the dashboard or via API:"
echo ""
echo "  1. Recent email activity:"
echo "     curl -X POST \"\$GATEWAY_URL/v1/brain/query\" \\"
echo "       -H \"Authorization: Bearer \$CLERK_JWT\" \\"
echo "       -d '{\"query\": \"What emails did I send this week?\"}'"
echo ""
echo "  2. Calendar suggestions from email:"
echo "     curl -X POST \"\$GATEWAY_URL/v1/brain/query\" \\"
echo "       -H \"Authorization: Bearer \$CLERK_JWT\" \\"
echo "       -d '{\"query\": \"Show me meetings suggested from emails\"}'"
echo ""
echo "  3. Email sync status:"
echo "     curl -X POST \"\$GATEWAY_URL/v1/brain/query\" \\"
echo "       -H \"Authorization: Bearer \$CLERK_JWT\" \\"
echo "       -d '{\"query\": \"When was my email last synced?\"}'"
echo ""

# Attempt a brain query if configured
if [[ -n "${CLERK_JWT:-}" ]]; then
    print_info "Attempting sample brain query..."

    brain_query='{"query": "What email events happened recently?"}'
    brain_response=$(http_post "$PATH_BRAIN_QUERY" "$brain_query" 2>/dev/null || echo '{"error": "failed"}')
    brain_status=$(get_status "$brain_response")

    if [[ "$brain_status" == "200" ]]; then
        print_success "Brain query successful"
        brain_body=$(get_body "$brain_response")
        answer=$(echo "$brain_body" | jq -r '.answer // .response // "No answer"' 2>/dev/null | head -c 200)
        print_info "Response preview: $answer..."
    else
        print_info "Brain query returned status: $brain_status (may not be configured)"
    fi
fi

# ==============================================================
# Summary
# ==============================================================
echo ""
echo "============================================================"
echo "  WINDOW F DASHBOARD VERIFICATION SUMMARY"
echo "============================================================"
echo ""

print_info "Golden Flow Events Verified: $VERIFIED / ${#GOLDEN_FLOW_EVENTS[@]}"
print_info "Golden Flow Events Missing: $MISSING"
print_info "Total Events Found: $total_events"
echo ""
print_info "Safety Checks Passed: $SAFETY_PASSED"
print_info "Safety Violations: $SAFETY_FAILED"
echo ""

# Final pass/fail determination
if [[ $MISSING -eq 0 && $SAFETY_FAILED -eq 0 ]]; then
    print_success "All Window F verifications passed!"
    echo ""
    echo "Pass Criteria Met:"
    echo "  [x] email.session_started present"
    echo "  [x] email.account_connected present"
    echo "  [x] email.sync_started present"
    echo "  [x] email.sync_completed present"
    echo "  [x] email.thread_opened present"
    echo "  [x] email.message_sent present"
    echo "  [x] No OAuth tokens in payloads"
    echo "  [x] No email bodies in payloads"
    exit 0
elif [[ $SAFETY_FAILED -gt 0 ]]; then
    print_failure "SAFETY VERIFICATION FAILED"
    echo ""
    echo "Critical Issues:"
    echo "  [!] Found forbidden content in payloads"
    echo "  [!] Review events for OAuth tokens or email bodies"
    exit 2
else
    print_failure "Some Window F verifications failed"
    echo ""
    echo "Missing Events:"
    for event_type in "${!GOLDEN_FLOW_EVENTS[@]}"; do
        actual=$(echo "$events_json" | jq -r "[.events[] | select(.type == \"$event_type\")] | length" 2>/dev/null || echo "0")
        if [[ "$actual" -lt "${GOLDEN_FLOW_EVENTS[$event_type]}" ]]; then
            echo "  [ ] $event_type (found: $actual, required: ${GOLDEN_FLOW_EVENTS[$event_type]})"
        fi
    done
    exit 1
fi
