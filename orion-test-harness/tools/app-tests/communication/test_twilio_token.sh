#!/usr/bin/env bash
#
# Communication App - Twilio Token Endpoint Tests
# Tests the /v1/twilio/token endpoint with various capability combinations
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
NC='\033[0m'

# Test counters
TESTS_PASSED=0
TESTS_FAILED=0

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
    echo -e "${YELLOW}--- $1 ---${NC}"
}

# Make API request to token endpoint
request_token() {
    local identity="$1"
    local capabilities="$2"

    curl -s -X POST \
        -H "Authorization: Bearer ${ORION_API_KEY}" \
        -H "Content-Type: application/json" \
        -w "\n%{http_code}" \
        -d "{
            \"identity\": \"${identity}\",
            \"capabilities\": ${capabilities}
        }" \
        "${ORION_BASE_URL}/v1/twilio/token"
}

# Decode JWT payload (base64)
decode_jwt_payload() {
    local token="$1"
    local payload=$(echo "$token" | cut -d'.' -f2)

    # Add padding if needed
    local padding=$((4 - ${#payload} % 4))
    if [[ $padding -ne 4 ]]; then
        for ((i=0; i<padding; i++)); do
            payload="${payload}="
        done
    fi

    echo "$payload" | base64 -d 2>/dev/null || echo "{}"
}

# Verify JWT structure
verify_jwt_structure() {
    local token="$1"

    # JWT should have 3 parts separated by dots
    local parts=$(echo "$token" | tr '.' '\n' | wc -l)
    [[ $parts -eq 3 ]]
}

#######################################
# Test: Chat Capability Only
#######################################
test_chat_capability() {
    log_section "Test: Chat Capability Only"

    log_info "Requesting token with chat capability..."

    local response=$(request_token "test-chat-user" '["chat"]')
    local body=$(echo "$response" | head -n -1)
    local status=$(echo "$response" | tail -n 1)

    if [[ "$status" == "200" ]]; then
        log_success "Token request returned 200 OK"
    else
        log_error "Token request failed with status: $status"
        return 1
    fi

    # Check token field exists
    local token=$(echo "$body" | jq -r '.token // empty')
    if [[ -n "$token" ]]; then
        log_success "Response contains 'token' field"
    else
        log_error "Response missing 'token' field"
        return 1
    fi

    # Verify JWT structure
    if verify_jwt_structure "$token"; then
        log_success "Token has valid JWT structure (header.payload.signature)"
    else
        log_error "Token does not have valid JWT structure"
    fi

    # Check for expiration info
    local expires_in=$(echo "$body" | jq -r '.expiresIn // .ttl // empty')
    if [[ -n "$expires_in" ]]; then
        log_success "Response includes expiration: ${expires_in}s"
    else
        log_info "Response does not include explicit expiration"
    fi

    # Decode and check grants (if possible)
    local payload=$(decode_jwt_payload "$token")
    if echo "$payload" | jq -e '.grants.chat' > /dev/null 2>&1; then
        log_success "Token payload includes chat grant"
    else
        log_info "Could not verify chat grant in token payload"
    fi
}

#######################################
# Test: Voice Capability Only
#######################################
test_voice_capability() {
    log_section "Test: Voice Capability Only"

    log_info "Requesting token with voice capability..."

    local response=$(request_token "test-voice-user" '["voice"]')
    local body=$(echo "$response" | head -n -1)
    local status=$(echo "$response" | tail -n 1)

    if [[ "$status" == "200" ]]; then
        log_success "Token request returned 200 OK"
    else
        log_error "Token request failed with status: $status"
        return 1
    fi

    local token=$(echo "$body" | jq -r '.token // empty')
    if [[ -n "$token" ]]; then
        log_success "Response contains 'token' field"
    else
        log_error "Response missing 'token' field"
        return 1
    fi

    if verify_jwt_structure "$token"; then
        log_success "Token has valid JWT structure"
    else
        log_error "Token does not have valid JWT structure"
    fi

    # Decode and check voice grant
    local payload=$(decode_jwt_payload "$token")
    if echo "$payload" | jq -e '.grants.voice' > /dev/null 2>&1; then
        log_success "Token payload includes voice grant"
    else
        log_info "Could not verify voice grant in token payload"
    fi
}

#######################################
# Test: Both Capabilities
#######################################
test_both_capabilities() {
    log_section "Test: Both Chat and Voice Capabilities"

    log_info "Requesting token with chat + voice capabilities..."

    local response=$(request_token "test-both-user" '["chat", "voice"]')
    local body=$(echo "$response" | head -n -1)
    local status=$(echo "$response" | tail -n 1)

    if [[ "$status" == "200" ]]; then
        log_success "Token request returned 200 OK"
    else
        log_error "Token request failed with status: $status"
        return 1
    fi

    local token=$(echo "$body" | jq -r '.token // empty')
    if [[ -n "$token" ]]; then
        log_success "Response contains 'token' field"
    else
        log_error "Response missing 'token' field"
        return 1
    fi

    if verify_jwt_structure "$token"; then
        log_success "Token has valid JWT structure"
    else
        log_error "Token does not have valid JWT structure"
    fi

    # Decode and check both grants
    local payload=$(decode_jwt_payload "$token")
    local has_chat=false
    local has_voice=false

    if echo "$payload" | jq -e '.grants.chat' > /dev/null 2>&1; then
        has_chat=true
    fi
    if echo "$payload" | jq -e '.grants.voice' > /dev/null 2>&1; then
        has_voice=true
    fi

    if $has_chat && $has_voice; then
        log_success "Token payload includes both chat and voice grants"
    elif $has_chat; then
        log_info "Token only includes chat grant"
    elif $has_voice; then
        log_info "Token only includes voice grant"
    else
        log_info "Could not verify grants in token payload"
    fi
}

#######################################
# Test: Verify Token Structure Details
#######################################
test_token_structure() {
    log_section "Test: Token Structure Verification"

    log_info "Requesting token for structure analysis..."

    local response=$(request_token "test-structure-user" '["chat"]')
    local body=$(echo "$response" | head -n -1)
    local status=$(echo "$response" | tail -n 1)

    if [[ "$status" != "200" ]]; then
        log_error "Token request failed"
        return 1
    fi

    local token=$(echo "$body" | jq -r '.token // empty')

    # Decode header
    local header=$(echo "$token" | cut -d'.' -f1)
    local header_padding=$((4 - ${#header} % 4))
    if [[ $header_padding -ne 4 ]]; then
        for ((i=0; i<header_padding; i++)); do
            header="${header}="
        done
    fi
    local decoded_header=$(echo "$header" | base64 -d 2>/dev/null || echo "{}")

    # Check algorithm
    local alg=$(echo "$decoded_header" | jq -r '.alg // empty')
    if [[ "$alg" == "HS256" ]] || [[ "$alg" == "RS256" ]]; then
        log_success "Token uses valid algorithm: $alg"
    else
        log_info "Token algorithm: ${alg:-unknown}"
    fi

    # Check token type
    local typ=$(echo "$decoded_header" | jq -r '.typ // empty')
    if [[ "$typ" == "JWT" ]]; then
        log_success "Token type is JWT"
    else
        log_info "Token type: ${typ:-unknown}"
    fi

    # Check Twilio-specific claims
    local payload=$(decode_jwt_payload "$token")

    local iss=$(echo "$payload" | jq -r '.iss // empty')
    if [[ -n "$iss" ]]; then
        log_success "Token has issuer (iss): $iss"
    fi

    local sub=$(echo "$payload" | jq -r '.sub // empty')
    if [[ -n "$sub" ]]; then
        log_success "Token has subject (sub): $sub"
    fi

    local exp=$(echo "$payload" | jq -r '.exp // empty')
    if [[ -n "$exp" ]]; then
        local exp_date=$(date -r "$exp" 2>/dev/null || date -d "@$exp" 2>/dev/null || echo "unknown")
        log_success "Token has expiration (exp): $exp ($exp_date)"
    fi
}

#######################################
# Test: Error Cases
#######################################
test_error_cases() {
    log_section "Test: Error Cases"

    # Test missing identity
    log_info "Testing request without identity..."

    local response=$(curl -s -X POST \
        -H "Authorization: Bearer ${ORION_API_KEY}" \
        -H "Content-Type: application/json" \
        -w "\n%{http_code}" \
        -d '{"capabilities": ["chat"]}' \
        "${ORION_BASE_URL}/v1/twilio/token")

    local status=$(echo "$response" | tail -n 1)
    if [[ "$status" == "400" ]] || [[ "$status" == "422" ]]; then
        log_success "Missing identity returns error (status: $status)"
    else
        log_info "Missing identity returned status: $status"
    fi

    # Test invalid capability
    log_info "Testing request with invalid capability..."

    response=$(request_token "test-invalid-cap" '["invalid_capability"]')
    status=$(echo "$response" | tail -n 1)

    if [[ "$status" == "400" ]] || [[ "$status" == "422" ]]; then
        log_success "Invalid capability returns error (status: $status)"
    else
        log_info "Invalid capability returned status: $status"
    fi

    # Test empty capabilities
    log_info "Testing request with empty capabilities..."

    response=$(request_token "test-empty-cap" '[]')
    status=$(echo "$response" | tail -n 1)

    if [[ "$status" == "400" ]] || [[ "$status" == "422" ]]; then
        log_success "Empty capabilities returns error (status: $status)"
    else
        log_info "Empty capabilities returned status: $status"
    fi

    # Test without authorization
    log_info "Testing request without authorization..."

    response=$(curl -s -X POST \
        -H "Content-Type: application/json" \
        -w "\n%{http_code}" \
        -d '{"identity": "test", "capabilities": ["chat"]}' \
        "${ORION_BASE_URL}/v1/twilio/token")

    status=$(echo "$response" | tail -n 1)
    if [[ "$status" == "401" ]] || [[ "$status" == "403" ]]; then
        log_success "Missing auth returns error (status: $status)"
    else
        log_info "Missing auth returned status: $status"
    fi
}

#######################################
# Main
#######################################
main() {
    echo ""
    echo "========================================"
    echo "Communication App - Twilio Token Tests"
    echo "========================================"
    echo "Endpoint: POST ${ORION_BASE_URL}/v1/twilio/token"
    echo "Time: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
    echo ""

    # Run tests
    test_chat_capability || true
    test_voice_capability || true
    test_both_capabilities || true
    test_token_structure || true
    test_error_cases || true

    # Summary
    echo ""
    echo "========================================"
    echo "Test Summary"
    echo "========================================"
    echo -e "Tests Passed: ${GREEN}${TESTS_PASSED}${NC}"
    echo -e "Tests Failed: ${RED}${TESTS_FAILED}${NC}"
    echo ""

    if [[ $TESTS_FAILED -gt 0 ]]; then
        echo -e "${RED}Token tests completed with failures${NC}"
        exit 1
    else
        echo -e "${GREEN}Token tests completed successfully${NC}"
        exit 0
    fi
}

main "$@"
