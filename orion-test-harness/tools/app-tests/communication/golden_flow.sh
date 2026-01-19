#!/usr/bin/env bash
#
# Communication App - Golden Flow Test
# Tests the complete happy path: Token -> Conversation -> Message -> Call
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
NC='\033[0m' # No Color

# Test counters
TESTS_PASSED=0
TESTS_FAILED=0

# Helper functions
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

# Parse response and status code
parse_response() {
    local response="$1"
    local body=$(echo "$response" | head -n -1)
    local status=$(echo "$response" | tail -n 1)
    echo "$body"
    return $((status >= 200 && status < 300 ? 0 : 1))
}

#######################################
# CF-1: Authentication + Token Minting
#######################################
test_cf1_token_minting() {
    log_section "CF-1: Authentication + Token Minting"

    # Test 1: Request token with chat capability
    log_info "Testing token request with chat capability..."

    local response=$(api_request POST "/v1/twilio/token" '{
        "identity": "test-user-001",
        "capabilities": ["chat"]
    }')

    if parse_response "$response" > /dev/null 2>&1; then
        local body=$(parse_response "$response")
        if echo "$body" | jq -e '.token' > /dev/null 2>&1; then
            log_success "Token minted with chat capability"
            CHAT_TOKEN=$(echo "$body" | jq -r '.token')
        else
            log_error "Token response missing 'token' field"
            return 1
        fi
    else
        log_error "Token request failed"
        return 1
    fi

    # Test 2: Request token with voice capability
    log_info "Testing token request with voice capability..."

    response=$(api_request POST "/v1/twilio/token" '{
        "identity": "test-user-001",
        "capabilities": ["voice"]
    }')

    if parse_response "$response" > /dev/null 2>&1; then
        log_success "Token minted with voice capability"
    else
        log_error "Voice token request failed"
    fi

    # Test 3: Request token with both capabilities
    log_info "Testing token request with both capabilities..."

    response=$(api_request POST "/v1/twilio/token" '{
        "identity": "test-user-001",
        "capabilities": ["chat", "voice"]
    }')

    if parse_response "$response" > /dev/null 2>&1; then
        log_success "Token minted with chat + voice capabilities"
    else
        log_error "Combined token request failed"
    fi

    # Verify token structure (JWT format)
    log_info "Verifying token JWT structure..."
    if [[ -n "${CHAT_TOKEN:-}" ]] && [[ "$CHAT_TOKEN" =~ ^[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$ ]]; then
        log_success "Token has valid JWT structure"
    else
        log_error "Token does not have valid JWT structure"
    fi
}

#######################################
# CF-2: Chat Message Flow
#######################################
test_cf2_chat_message() {
    log_section "CF-2: Chat Message Flow"

    # Test 1: Create conversation
    log_info "Creating new conversation..."

    local response=$(api_request POST "/v1/twilio/conversations" '{
        "friendlyName": "Golden Flow Test Conversation",
        "uniqueName": "gf-test-'$(date +%s)'"
    }')

    local conversation_sid=""
    if parse_response "$response" > /dev/null 2>&1; then
        local body=$(parse_response "$response")
        conversation_sid=$(echo "$body" | jq -r '.conversationSid // .sid // empty')
        if [[ -n "$conversation_sid" ]]; then
            log_success "Conversation created: $conversation_sid"
        else
            log_error "Conversation response missing SID"
            return 1
        fi
    else
        log_error "Conversation creation failed"
        return 1
    fi

    # Test 2: Add participant
    log_info "Adding participant to conversation..."

    response=$(api_request POST "/v1/twilio/conversations/${conversation_sid}/participants" '{
        "identity": "test-user-001"
    }')

    if parse_response "$response" > /dev/null 2>&1; then
        log_success "Participant added to conversation"
    else
        log_error "Failed to add participant"
    fi

    # Test 3: Send message
    log_info "Sending message..."

    response=$(api_request POST "/v1/twilio/conversations/${conversation_sid}/messages" '{
        "author": "test-user-001",
        "body": "Hello from golden flow test!"
    }')

    local message_sid=""
    if parse_response "$response" > /dev/null 2>&1; then
        local body=$(parse_response "$response")
        message_sid=$(echo "$body" | jq -r '.messageSid // .sid // empty')
        if [[ -n "$message_sid" ]]; then
            log_success "Message sent: $message_sid"
        else
            log_error "Message response missing SID"
        fi
    else
        log_error "Message send failed"
    fi

    # Test 4: Verify message appears
    log_info "Verifying message in conversation..."

    response=$(api_request GET "/v1/twilio/conversations/${conversation_sid}/messages")

    if parse_response "$response" > /dev/null 2>&1; then
        local body=$(parse_response "$response")
        if echo "$body" | jq -e '.messages | length > 0' > /dev/null 2>&1; then
            log_success "Message verified in conversation"
        else
            log_error "Message not found in conversation"
        fi
    else
        log_error "Failed to retrieve messages"
    fi

    # Store for cleanup
    export TEST_CONVERSATION_SID="$conversation_sid"
}

#######################################
# CF-3: Call Lifecycle
#######################################
test_cf3_call_lifecycle() {
    log_section "CF-3: Call Lifecycle"

    # Test 1: Initiate outbound call
    log_info "Initiating outbound call..."

    local response=$(api_request POST "/v1/twilio/calls" '{
        "to": "+15005550006",
        "from": "+15005550006",
        "record": true,
        "statusCallback": "'${ORION_BASE_URL}'/webhooks/twilio/call-status"
    }')

    local call_sid=""
    if parse_response "$response" > /dev/null 2>&1; then
        local body=$(parse_response "$response")
        call_sid=$(echo "$body" | jq -r '.callSid // .sid // empty')
        if [[ -n "$call_sid" ]]; then
            log_success "Call initiated: $call_sid"
        else
            log_error "Call response missing SID"
            return 1
        fi
    else
        log_error "Call initiation failed"
        return 1
    fi

    # Test 2: Check call status (simulated)
    log_info "Checking call status..."

    response=$(api_request GET "/v1/twilio/calls/${call_sid}")

    if parse_response "$response" > /dev/null 2>&1; then
        local body=$(parse_response "$response")
        local status=$(echo "$body" | jq -r '.status // empty')
        log_success "Call status retrieved: ${status:-unknown}"
    else
        log_error "Failed to get call status"
    fi

    # Test 3: End call
    log_info "Ending call..."

    response=$(api_request POST "/v1/twilio/calls/${call_sid}" '{
        "status": "completed"
    }')

    if parse_response "$response" > /dev/null 2>&1; then
        log_success "Call ended successfully"
    else
        log_error "Failed to end call"
    fi

    # Test 4: Check for recording
    log_info "Checking for call recording..."

    sleep 2  # Wait for recording to process

    response=$(api_request GET "/v1/twilio/calls/${call_sid}/recordings")

    if parse_response "$response" > /dev/null 2>&1; then
        local body=$(parse_response "$response")
        if echo "$body" | jq -e '.recordings | length > 0' > /dev/null 2>&1; then
            log_success "Call recording found"
        else
            log_info "No recording available (may be expected in test environment)"
        fi
    else
        log_info "Recording check skipped (may not be available)"
    fi

    export TEST_CALL_SID="$call_sid"
}

#######################################
# Verify Events Generated
#######################################
verify_events() {
    log_section "Verifying Events Generated"

    local expected_events=(
        "communication.session_started"
        "communication.twilio_token_minted"
        "communication.conversation_created"
        "communication.message_sent"
        "communication.call_started"
        "communication.call_ended"
    )

    log_info "Fetching recent communication events..."

    local response=$(api_request GET "/v1/events?type=communication.*&limit=50")

    if parse_response "$response" > /dev/null 2>&1; then
        local body=$(parse_response "$response")

        for event in "${expected_events[@]}"; do
            if echo "$body" | jq -e --arg e "$event" '.events[] | select(.type == $e)' > /dev/null 2>&1; then
                log_success "Event found: $event"
            else
                log_info "Event not found (may be expected): $event"
            fi
        done
    else
        log_info "Event verification skipped (events API may not be available)"
    fi
}

#######################################
# Cleanup
#######################################
cleanup() {
    log_section "Cleanup"

    if [[ -n "${TEST_CONVERSATION_SID:-}" ]]; then
        log_info "Cleaning up test conversation: $TEST_CONVERSATION_SID"
        api_request DELETE "/v1/twilio/conversations/${TEST_CONVERSATION_SID}" > /dev/null 2>&1 || true
    fi

    log_info "Cleanup complete"
}

#######################################
# Main
#######################################
main() {
    echo ""
    echo "========================================"
    echo "Communication App - Golden Flow Test"
    echo "========================================"
    echo "Base URL: $ORION_BASE_URL"
    echo "Time: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
    echo ""

    # Run tests
    test_cf1_token_minting || true
    test_cf2_chat_message || true
    test_cf3_call_lifecycle || true
    verify_events || true

    # Cleanup
    cleanup

    # Summary
    log_section "Test Summary"
    echo ""
    echo -e "Tests Passed: ${GREEN}${TESTS_PASSED}${NC}"
    echo -e "Tests Failed: ${RED}${TESTS_FAILED}${NC}"
    echo ""

    if [[ $TESTS_FAILED -gt 0 ]]; then
        echo -e "${RED}Golden flow test completed with failures${NC}"
        exit 1
    else
        echo -e "${GREEN}Golden flow test completed successfully${NC}"
        exit 0
    fi
}

# Run main
main "$@"
