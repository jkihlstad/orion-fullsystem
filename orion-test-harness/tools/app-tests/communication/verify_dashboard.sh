#!/usr/bin/env bash
#
# Communication App - Dashboard Verification
# Verifies communication events appear correctly in the Orion Dashboard
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../../common/test_helpers.sh" 2>/dev/null || true

# Configuration
ORION_BASE_URL="${ORION_BASE_URL:-http://localhost:8080}"
ORION_API_KEY="${ORION_API_KEY:-test-api-key}"
ORION_DASHBOARD_URL="${ORION_DASHBOARD_URL:-http://localhost:3000}"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

# Test counters
CHECKS_PASSED=0
CHECKS_FAILED=0

log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[PASS]${NC} $1"
    ((CHECKS_PASSED++))
}

log_error() {
    echo -e "${RED}[FAIL]${NC} $1"
    ((CHECKS_FAILED++))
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

#######################################
# 1. Filter Communication Events
#######################################
filter_communication_events() {
    log_section "1. Filter Communication Events"

    log_info "Querying events with type: communication.*"
    echo ""

    local response=$(api_request GET "/v1/events?type=communication.*&limit=50")
    local body=$(echo "$response" | head -n -1)
    local status=$(echo "$response" | tail -n 1)

    if [[ "$status" != "200" ]]; then
        log_error "Failed to fetch events (status: $status)"
        return 1
    fi

    local total_events=$(echo "$body" | jq -r '.events | length // 0')
    log_info "Total communication events found: $total_events"
    echo ""

    # Group by event type
    log_info "Events by type:"
    echo "$body" | jq -r '.events | group_by(.type) | .[] | "  \(.[0].type): \(length)"' 2>/dev/null || echo "  (unable to group)"
    echo ""

    if [[ "$total_events" -gt 0 ]]; then
        log_success "Communication events are being recorded"
    else
        log_error "No communication events found"
    fi

    # Show dashboard filter instructions
    echo ""
    echo -e "${CYAN}Dashboard Filter Instructions:${NC}"
    echo "  1. Navigate to: ${ORION_DASHBOARD_URL}/events"
    echo "  2. In the filter panel, set Event Type to: communication.*"
    echo "  3. Set Time Range to: Last 24 hours"
    echo "  4. Click 'Apply Filters'"
}

#######################################
# 2. Verify message_sent Metadata
#######################################
verify_message_sent_metadata() {
    log_section "2. Verify message_sent Metadata"

    log_info "Fetching communication.message_sent events..."

    local response=$(api_request GET "/v1/events?type=communication.message_sent&limit=5")
    local body=$(echo "$response" | head -n -1)
    local status=$(echo "$response" | tail -n 1)

    if [[ "$status" != "200" ]]; then
        log_error "Failed to fetch events (status: $status)"
        return 1
    fi

    local event_count=$(echo "$body" | jq -r '.events | length // 0')

    if [[ "$event_count" -eq 0 ]]; then
        log_info "No message_sent events found - send a message to generate one"
        return 0
    fi

    log_info "Analyzing message_sent event metadata..."
    echo ""

    local event=$(echo "$body" | jq '.events[0]')
    local metadata=$(echo "$event" | jq '.metadata // {}')

    # Required fields for message_sent
    local required_fields=("messageSid" "conversationSid" "body")
    local optional_fields=("author" "mediaUrls" "timestamp" "index")

    echo "Required fields:"
    for field in "${required_fields[@]}"; do
        local value=$(echo "$metadata" | jq -r ".${field} // \"NOT_PRESENT\"")
        if [[ "$value" != "NOT_PRESENT" ]] && [[ "$value" != "null" ]]; then
            echo -e "  ${GREEN}✓${NC} $field: $value"
            log_success "message_sent has $field"
        else
            echo -e "  ${RED}✗${NC} $field: missing"
            log_error "message_sent missing $field"
        fi
    done

    echo ""
    echo "Optional fields:"
    for field in "${optional_fields[@]}"; do
        local value=$(echo "$metadata" | jq -r ".${field} // \"NOT_PRESENT\"")
        if [[ "$value" != "NOT_PRESENT" ]] && [[ "$value" != "null" ]]; then
            echo -e "  ${GREEN}✓${NC} $field: $value"
        else
            echo -e "  ${CYAN}○${NC} $field: not set"
        fi
    done

    # Verify SID formats
    echo ""
    log_info "Verifying SID formats..."

    local message_sid=$(echo "$metadata" | jq -r '.messageSid // ""')
    if [[ "$message_sid" =~ ^(SM|IM)[a-f0-9]{32}$ ]]; then
        log_success "messageSid has valid Twilio format"
    elif [[ -n "$message_sid" ]]; then
        log_info "messageSid format may be non-standard: $message_sid"
    fi

    local conversation_sid=$(echo "$metadata" | jq -r '.conversationSid // ""')
    if [[ "$conversation_sid" =~ ^CH[a-f0-9]{32}$ ]]; then
        log_success "conversationSid has valid Twilio format"
    elif [[ -n "$conversation_sid" ]]; then
        log_info "conversationSid format may be non-standard: $conversation_sid"
    fi
}

#######################################
# 3. Verify call_recording_uploaded Metadata
#######################################
verify_call_recording_metadata() {
    log_section "3. Verify call_recording_uploaded Metadata"

    log_info "Fetching communication.call_recording_uploaded events..."

    local response=$(api_request GET "/v1/events?type=communication.call_recording_uploaded&limit=5")
    local body=$(echo "$response" | head -n -1)
    local status=$(echo "$response" | tail -n 1)

    if [[ "$status" != "200" ]]; then
        log_error "Failed to fetch events (status: $status)"
        return 1
    fi

    local event_count=$(echo "$body" | jq -r '.events | length // 0')

    if [[ "$event_count" -eq 0 ]]; then
        log_info "No call_recording_uploaded events found - make a recorded call to generate one"
        return 0
    fi

    log_info "Analyzing call_recording_uploaded event metadata..."
    echo ""

    local event=$(echo "$body" | jq '.events[0]')
    local metadata=$(echo "$event" | jq '.metadata // {}')

    # Required fields for call_recording_uploaded
    local required_fields=("callSid" "blobRef" "duration")
    local optional_fields=("format" "sizeBytes" "recordingSid" "channels")

    echo "Required fields:"
    for field in "${required_fields[@]}"; do
        local value=$(echo "$metadata" | jq -r ".${field} // \"NOT_PRESENT\"")
        if [[ "$value" != "NOT_PRESENT" ]] && [[ "$value" != "null" ]]; then
            echo -e "  ${GREEN}✓${NC} $field: $value"
            log_success "call_recording_uploaded has $field"
        else
            echo -e "  ${RED}✗${NC} $field: missing"
            log_error "call_recording_uploaded missing $field"
        fi
    done

    echo ""
    echo "Optional fields:"
    for field in "${optional_fields[@]}"; do
        local value=$(echo "$metadata" | jq -r ".${field} // \"NOT_PRESENT\"")
        if [[ "$value" != "NOT_PRESENT" ]] && [[ "$value" != "null" ]]; then
            echo -e "  ${GREEN}✓${NC} $field: $value"
        else
            echo -e "  ${CYAN}○${NC} $field: not set"
        fi
    done

    # Verify blobRef is present and valid
    echo ""
    log_info "Verifying blobRef..."

    local blob_ref=$(echo "$metadata" | jq -r '.blobRef // ""')
    if [[ -n "$blob_ref" ]]; then
        log_success "blobRef is present: $blob_ref"

        # Optionally verify blob exists
        log_info "Checking blob accessibility..."
        local blob_response=$(api_request GET "/v1/blobs/${blob_ref}" 2>/dev/null || echo "")
        if [[ -n "$blob_response" ]] && [[ $(echo "$blob_response" | tail -n 1) == "200" ]]; then
            log_success "Blob is accessible"
        else
            log_info "Blob accessibility check skipped or failed"
        fi
    else
        log_error "blobRef is missing"
    fi
}

#######################################
# 4. Example Brain Queries
#######################################
test_brain_queries() {
    log_section "4. Example Brain Queries for Conversations"

    echo "The following queries can be used in the Brain interface to"
    echo "retrieve communication-related information:"
    echo ""

    local queries=(
        "Show me all conversations from the last week"
        "What was the average call duration yesterday?"
        "How many messages were sent to +1234567890?"
        "What is the current A2P compliance status?"
        "List all call recordings from today"
        "Show messages containing 'urgent'"
        "Which phone numbers have been purchased this month?"
    )

    echo -e "${CYAN}Example Queries:${NC}"
    for query in "${queries[@]}"; do
        echo "  • $query"
    done

    echo ""
    log_info "Testing brain query API..."

    # Test a simple brain query
    local response=$(api_request POST "/v1/brain/query" '{
        "query": "Show recent communication events",
        "filters": {
            "eventTypes": ["communication.*"],
            "limit": 10
        }
    }')

    local status=$(echo "$response" | tail -n 1)

    if [[ "$status" == "200" ]]; then
        log_success "Brain query API is accessible"

        local body=$(echo "$response" | head -n -1)
        local result_count=$(echo "$body" | jq -r '.results | length // .events | length // 0')
        log_info "Query returned $result_count results"
    else
        log_info "Brain query API returned status: $status"
    fi

    echo ""
    echo -e "${CYAN}Dashboard Brain Interface:${NC}"
    echo "  1. Navigate to: ${ORION_DASHBOARD_URL}/brain"
    echo "  2. Enter a natural language query"
    echo "  3. Review the AI-generated response"
    echo "  4. Click on event links to view details"
}

#######################################
# 5. Event Timeline Verification
#######################################
verify_event_timeline() {
    log_section "5. Event Timeline Verification"

    log_info "Checking event chronology..."

    local response=$(api_request GET "/v1/events?type=communication.*&limit=20&sort=timestamp:desc")
    local body=$(echo "$response" | head -n -1)
    local status=$(echo "$response" | tail -n 1)

    if [[ "$status" != "200" ]]; then
        log_error "Failed to fetch events"
        return 1
    fi

    local event_count=$(echo "$body" | jq -r '.events | length // 0')

    if [[ "$event_count" -eq 0 ]]; then
        log_info "No events to verify timeline"
        return 0
    fi

    echo ""
    echo "Recent Communication Events Timeline:"
    echo "--------------------------------------"

    echo "$body" | jq -r '.events[] | "\(.timestamp) | \(.type | split(".")[1]) | \(.metadata | keys | join(", ") | .[0:50])"' 2>/dev/null | head -20 || \
    echo "$body" | jq -r '.events[] | "\(.type)"' | head -20

    echo ""

    # Verify timestamps are in order
    local timestamps=$(echo "$body" | jq -r '.events[].timestamp' 2>/dev/null)
    local prev_ts=""
    local in_order=true

    while read -r ts; do
        if [[ -n "$prev_ts" ]] && [[ "$ts" > "$prev_ts" ]]; then
            in_order=false
            break
        fi
        prev_ts="$ts"
    done <<< "$timestamps"

    if $in_order; then
        log_success "Events are in correct chronological order"
    else
        log_error "Events are not in correct chronological order"
    fi
}

#######################################
# 6. Dashboard Health Check
#######################################
dashboard_health_check() {
    log_section "6. Dashboard Health Check"

    log_info "Checking dashboard accessibility..."

    # Check if dashboard is reachable
    local dashboard_status=$(curl -s -o /dev/null -w "%{http_code}" "${ORION_DASHBOARD_URL}" 2>/dev/null || echo "000")

    if [[ "$dashboard_status" == "200" ]] || [[ "$dashboard_status" == "302" ]]; then
        log_success "Dashboard is accessible at ${ORION_DASHBOARD_URL}"
    else
        log_info "Dashboard returned status: $dashboard_status"
    fi

    # Check API health
    log_info "Checking API health..."

    local api_response=$(api_request GET "/health")
    local api_status=$(echo "$api_response" | tail -n 1)

    if [[ "$api_status" == "200" ]]; then
        log_success "API is healthy"
    else
        log_info "API health check returned: $api_status"
    fi

    echo ""
    echo -e "${CYAN}Dashboard URLs:${NC}"
    echo "  Events:        ${ORION_DASHBOARD_URL}/events"
    echo "  Brain:         ${ORION_DASHBOARD_URL}/brain"
    echo "  Communication: ${ORION_DASHBOARD_URL}/apps/communication"
    echo "  Settings:      ${ORION_DASHBOARD_URL}/settings"
}

#######################################
# Main
#######################################
main() {
    echo ""
    echo "========================================"
    echo "Communication App - Dashboard Verification"
    echo "========================================"
    echo "API URL:       $ORION_BASE_URL"
    echo "Dashboard URL: $ORION_DASHBOARD_URL"
    echo "Time:          $(date -u +%Y-%m-%dT%H:%M:%SZ)"
    echo ""

    # Run verifications
    filter_communication_events || true
    verify_message_sent_metadata || true
    verify_call_recording_metadata || true
    test_brain_queries || true
    verify_event_timeline || true
    dashboard_health_check || true

    # Summary
    echo ""
    echo "========================================"
    echo "Verification Summary"
    echo "========================================"
    echo -e "Checks Passed: ${GREEN}${CHECKS_PASSED}${NC}"
    echo -e "Checks Failed: ${RED}${CHECKS_FAILED}${NC}"
    echo ""

    if [[ $CHECKS_FAILED -gt 0 ]]; then
        echo -e "${YELLOW}Some dashboard verifications require manual review.${NC}"
        echo "Please check the dashboard UI to confirm event visibility."
        exit 1
    else
        echo -e "${GREEN}Dashboard verification completed successfully${NC}"
        exit 0
    fi
}

main "$@"
