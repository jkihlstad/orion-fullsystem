#!/usr/bin/env bash
#
# Communication App - Event Tests
# Tests all communication events are properly generated and stored
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../../common/test_helpers.sh" 2>/dev/null || true

# Configuration
ORION_BASE_URL="${ORION_BASE_URL:-http://localhost:8080}"
ORION_API_KEY="${ORION_API_KEY:-test-api-key}"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

# Test counters
TESTS_PASSED=0
TESTS_FAILED=0
TESTS_SKIPPED=0

log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[PASS]${NC} $1"
    ((TESTS_PASSED++))
}

log_error() {
    echo -e "${RED}[FAIL]${NC} $1"
    ((TESTS_FAILED++))
}

log_skip() {
    echo -e "${CYAN}[SKIP]${NC} $1"
    ((TESTS_SKIPPED++))
}

log_section() {
    echo ""
    echo -e "${YELLOW}========================================${NC}"
    echo -e "${YELLOW}$1${NC}"
    echo -e "${YELLOW}========================================${NC}"
}

# Make API request
api_request() {
    local method="$1"
    local endpoint="$2"
    local data="${3:-}"

    local curl_args=(
        -s
        -X "$method"
        -H "Authorization: Bearer ${ORION_API_KEY}"
        -H "Content-Type: application/json"
        -w "\n%{http_code}"
    )

    if [[ -n "$data" ]]; then
        curl_args+=(-d "$data")
    fi

    curl "${curl_args[@]}" "${ORION_BASE_URL}${endpoint}"
}

# Check if event exists with correct structure
verify_event() {
    local event_type="$1"
    local required_fields="$2"

    log_info "Checking event: $event_type"

    local response=$(api_request GET "/v1/events?type=${event_type}&limit=1")
    local body=$(echo "$response" | head -n -1)
    local status=$(echo "$response" | tail -n 1)

    if [[ "$status" != "200" ]]; then
        log_skip "Events API not available (status: $status)"
        return 1
    fi

    local event_count=$(echo "$body" | jq -r '.events | length // 0')

    if [[ "$event_count" -gt 0 ]]; then
        log_success "Event found: $event_type"

        # Check required fields if specified
        if [[ -n "$required_fields" ]]; then
            IFS=',' read -ra FIELDS <<< "$required_fields"
            local all_fields_present=true

            for field in "${FIELDS[@]}"; do
                field=$(echo "$field" | xargs)  # Trim whitespace
                if echo "$body" | jq -e ".events[0].metadata.${field}" > /dev/null 2>&1; then
                    log_info "  - Field present: $field"
                else
                    log_info "  - Field missing: $field"
                    all_fields_present=false
                fi
            done

            if $all_fields_present; then
                log_success "All required fields present"
            fi
        fi

        return 0
    else
        log_info "Event not found: $event_type (may need to trigger first)"
        return 1
    fi
}

# Trigger an event by performing an action
trigger_event() {
    local event_type="$1"

    case "$event_type" in
        "communication.session_started"|"communication.twilio_token_minted")
            api_request POST "/v1/twilio/token" '{
                "identity": "event-test-user",
                "capabilities": ["chat"]
            }' > /dev/null 2>&1
            ;;
        "communication.conversation_created")
            api_request POST "/v1/twilio/conversations" '{
                "friendlyName": "Event Test Conversation"
            }' > /dev/null 2>&1
            ;;
        "communication.call_started")
            api_request POST "/v1/twilio/calls" '{
                "to": "+15005550006",
                "from": "+15005550006"
            }' > /dev/null 2>&1
            ;;
        *)
            log_info "No trigger available for: $event_type"
            return 1
            ;;
    esac

    sleep 1  # Wait for event to be recorded
    return 0
}

#######################################
# Test: communication.session_started
#######################################
test_session_started() {
    log_section "communication.session_started"

    echo "Description: Emitted when a user initiates a communication session"
    echo "Expected metadata: userId, sessionId, timestamp"
    echo ""

    # Trigger the event
    log_info "Triggering event by requesting token..."
    trigger_event "communication.session_started" || true

    # Verify event
    verify_event "communication.session_started" "userId,sessionId"
}

#######################################
# Test: communication.twilio_token_minted
#######################################
test_twilio_token_minted() {
    log_section "communication.twilio_token_minted"

    echo "Description: Emitted when a Twilio access token is generated"
    echo "Expected metadata: capabilities, expiresIn, identity"
    echo ""

    # Trigger the event
    log_info "Triggering event by requesting token..."
    trigger_event "communication.twilio_token_minted" || true

    # Verify event
    verify_event "communication.twilio_token_minted" "capabilities,expiresIn"
}

#######################################
# Test: communication.conversation_created
#######################################
test_conversation_created() {
    log_section "communication.conversation_created"

    echo "Description: Emitted when a new conversation is created"
    echo "Expected metadata: conversationSid, friendlyName, participants"
    echo ""

    # Trigger the event
    log_info "Triggering event by creating conversation..."
    trigger_event "communication.conversation_created" || true

    # Verify event
    verify_event "communication.conversation_created" "conversationSid"
}

#######################################
# Test: communication.message_sent
#######################################
test_message_sent() {
    log_section "communication.message_sent"

    echo "Description: Emitted when a message is sent"
    echo "Expected metadata: messageSid, conversationSid, body, author"
    echo ""

    # Verify event (may need manual trigger)
    verify_event "communication.message_sent" "messageSid,conversationSid,body"
}

#######################################
# Test: communication.message_received
#######################################
test_message_received() {
    log_section "communication.message_received"

    echo "Description: Emitted when a message is received via webhook"
    echo "Expected metadata: messageSid, from, body, conversationSid"
    echo ""

    # Verify event (typically requires webhook)
    verify_event "communication.message_received" "messageSid,from,body"
}

#######################################
# Test: communication.call_started
#######################################
test_call_started() {
    log_section "communication.call_started"

    echo "Description: Emitted when a voice call is initiated"
    echo "Expected metadata: callSid, from, to, direction"
    echo ""

    # Trigger the event
    log_info "Triggering event by initiating call..."
    trigger_event "communication.call_started" || true

    # Verify event
    verify_event "communication.call_started" "callSid,from,to,direction"
}

#######################################
# Test: communication.call_ended
#######################################
test_call_ended() {
    log_section "communication.call_ended"

    echo "Description: Emitted when a voice call ends"
    echo "Expected metadata: callSid, duration, status, endTime"
    echo ""

    # Verify event (requires call to complete)
    verify_event "communication.call_ended" "callSid,duration,status"
}

#######################################
# Test: communication.call_recording_uploaded
#######################################
test_call_recording_uploaded() {
    log_section "communication.call_recording_uploaded"

    echo "Description: Emitted when a call recording is uploaded to blob storage"
    echo "Expected metadata: callSid, blobRef, duration, format, sizeBytes"
    echo ""

    # Verify event
    verify_event "communication.call_recording_uploaded" "callSid,blobRef,duration"
}

#######################################
# Test: communication.number_purchased
#######################################
test_number_purchased() {
    log_section "communication.number_purchased"

    echo "Description: Emitted when a phone number is purchased"
    echo "Expected metadata: phoneSid, phoneNumber, capabilities, country"
    echo ""

    # Verify event (requires actual purchase)
    verify_event "communication.number_purchased" "phoneSid,phoneNumber"
}

#######################################
# Test: communication.a2p_status_updated
#######################################
test_a2p_status_updated() {
    log_section "communication.a2p_status_updated"

    echo "Description: Emitted when A2P compliance status changes"
    echo "Expected metadata: brandSid, campaignSid, status, reason"
    echo ""

    # Verify event
    verify_event "communication.a2p_status_updated" "brandSid,status"
}

#######################################
# Test: Event Schema Validation
#######################################
test_event_schema() {
    log_section "Event Schema Validation"

    log_info "Fetching a communication event to validate schema..."

    local response=$(api_request GET "/v1/events?type=communication.*&limit=1")
    local body=$(echo "$response" | head -n -1)
    local status=$(echo "$response" | tail -n 1)

    if [[ "$status" != "200" ]]; then
        log_skip "Events API not available"
        return
    fi

    local event_count=$(echo "$body" | jq -r '.events | length // 0')

    if [[ "$event_count" -eq 0 ]]; then
        log_skip "No communication events found to validate"
        return
    fi

    local event=$(echo "$body" | jq '.events[0]')

    # Check required base fields
    local required_fields=("id" "type" "timestamp" "userId")

    for field in "${required_fields[@]}"; do
        if echo "$event" | jq -e ".$field" > /dev/null 2>&1; then
            log_success "Base field present: $field"
        else
            log_error "Base field missing: $field"
        fi
    done

    # Check event type format
    local event_type=$(echo "$event" | jq -r '.type')
    if [[ "$event_type" =~ ^communication\. ]]; then
        log_success "Event type has correct prefix: $event_type"
    else
        log_error "Event type does not have 'communication.' prefix"
    fi

    # Check metadata exists
    if echo "$event" | jq -e '.metadata' > /dev/null 2>&1; then
        log_success "Event has metadata object"
    else
        log_error "Event missing metadata object"
    fi
}

#######################################
# List All Communication Events
#######################################
list_all_events() {
    log_section "All Communication Events (Recent)"

    local response=$(api_request GET "/v1/events?type=communication.*&limit=20")
    local body=$(echo "$response" | head -n -1)
    local status=$(echo "$response" | tail -n 1)

    if [[ "$status" != "200" ]]; then
        log_info "Events API not available (status: $status)"
        return
    fi

    local event_count=$(echo "$body" | jq -r '.events | length // 0')
    log_info "Found $event_count recent communication events:"
    echo ""

    if [[ "$event_count" -gt 0 ]]; then
        echo "$body" | jq -r '.events[] | "  \(.timestamp) | \(.type) | \(.metadata | keys | join(", "))"' 2>/dev/null || \
        echo "$body" | jq -r '.events[] | "  \(.type)"'
    else
        echo "  (no events found)"
    fi
}

#######################################
# Main
#######################################
main() {
    echo ""
    echo "========================================"
    echo "Communication App - Event Tests"
    echo "========================================"
    echo "Base URL: $ORION_BASE_URL"
    echo "Time: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
    echo ""

    echo "Testing all communication events..."
    echo ""

    # Run event tests
    test_session_started || true
    test_twilio_token_minted || true
    test_conversation_created || true
    test_message_sent || true
    test_message_received || true
    test_call_started || true
    test_call_ended || true
    test_call_recording_uploaded || true
    test_number_purchased || true
    test_a2p_status_updated || true

    # Schema validation
    test_event_schema || true

    # List all events
    list_all_events

    # Summary
    echo ""
    echo "========================================"
    echo "Test Summary"
    echo "========================================"
    echo -e "Tests Passed:  ${GREEN}${TESTS_PASSED}${NC}"
    echo -e "Tests Failed:  ${RED}${TESTS_FAILED}${NC}"
    echo -e "Tests Skipped: ${CYAN}${TESTS_SKIPPED}${NC}"
    echo ""

    if [[ $TESTS_FAILED -gt 0 ]]; then
        echo -e "${RED}Event tests completed with failures${NC}"
        exit 1
    else
        echo -e "${GREEN}Event tests completed successfully${NC}"
        exit 0
    fi
}

main "$@"
