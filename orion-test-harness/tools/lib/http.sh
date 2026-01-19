#!/bin/bash
# HTTP Helper Library for Orion Golden Spine Tests
# Provides authenticated request functions and response validation

set -euo pipefail

# Source HMAC and JWT libraries
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[[ -f "$SCRIPT_DIR/hmac.sh" ]] && source "$SCRIPT_DIR/hmac.sh"
[[ -f "$SCRIPT_DIR/jwt.sh" ]] && source "$SCRIPT_DIR/jwt.sh"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

# Spine state directory
SPINE_STATE_DIR="/tmp/orion_spine"

# ============================================================================
# Colored Output Helpers
# ============================================================================

# Print success message (green checkmark)
ok() {
    local message="$1"
    echo -e "${GREEN}[OK]${NC} $message"
}

# Print failure message (red X)
fail() {
    local message="$1"
    echo -e "${RED}[FAIL]${NC} $message"
}

# Print warning message (yellow)
warn() {
    local message="$1"
    echo -e "${YELLOW}[WARN]${NC} $message"
}

# Print info message (blue)
info() {
    local message="$1"
    echo -e "${BLUE}[INFO]${NC} $message"
}

# ============================================================================
# State Management
# ============================================================================

# Initialize state directory
init_state_dir() {
    mkdir -p "$SPINE_STATE_DIR"
    echo "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$SPINE_STATE_DIR/run_started"
    # Clear previous event IDs
    rm -f "$SPINE_STATE_DIR"/event_ids_* "$SPINE_STATE_DIR/all_event_ids" 2>/dev/null || true
}

# Store event ID for later verification
store_event_id() {
    local event_type="$1"
    local event_id="$2"

    mkdir -p "$SPINE_STATE_DIR"
    echo "$event_id" >> "$SPINE_STATE_DIR/event_ids_${event_type}"
    echo "$event_id" >> "$SPINE_STATE_DIR/all_event_ids"
}

# Get stored event IDs
get_event_ids() {
    local event_type="${1:-all}"

    if [[ "$event_type" == "all" ]]; then
        cat "$SPINE_STATE_DIR/all_event_ids" 2>/dev/null || echo ""
    else
        cat "$SPINE_STATE_DIR/event_ids_${event_type}" 2>/dev/null || echo ""
    fi
}

# Get count of stored event IDs
get_event_count() {
    local event_type="${1:-all}"
    local ids
    ids=$(get_event_ids "$event_type")
    if [[ -z "$ids" ]]; then
        echo "0"
    else
        echo "$ids" | wc -l | tr -d ' '
    fi
}

# ============================================================================
# Environment Loading
# ============================================================================

# Load environment variables
load_env() {
    local script_dir
    script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

    # Try env.sh first (sourced script), then .env, then env.example
    if [[ -f "$script_dir/env.sh" ]]; then
        source "$script_dir/env.sh"
    elif [[ -f "$script_dir/.env" ]]; then
        set -a
        source "$script_dir/.env"
        set +a
    elif [[ -f "$script_dir/env.example" ]]; then
        warn "Using env.example - copy to env.sh and configure"
        set -a
        source "$script_dir/env.example"
        set +a
    else
        fail "No env.sh, .env, or env.example found"
        exit 1
    fi

    # Export path variables
    export PATH_HEALTH="${PATH_HEALTH:-/health}"
    export PATH_CONSENT_GET="${PATH_CONSENT_GET:-/v1/consent/get}"
    export PATH_BLOBS_SIGN="${PATH_BLOBS_SIGN:-/v1/blobs/signUpload}"
    export PATH_EVENTS_INGEST="${PATH_EVENTS_INGEST:-/v1/events/ingest}"
    export PATH_ADMIN_DELIVERY="${PATH_ADMIN_DELIVERY:-/v1/admin/delivery/status}"
    export PATH_ADMIN_RECENT="${PATH_ADMIN_RECENT:-/v1/admin/delivery/recent}"
    export PATH_EVENTS_LIST="${PATH_EVENTS_LIST:-/v1/events/list}"
    export PATH_BRAIN_QUERY="${PATH_BRAIN_QUERY:-/v1/brain/query}"
    export DASHBOARD_EXPECT_EVENT_LOOKBACK_DAYS="${DASHBOARD_EXPECT_EVENT_LOOKBACK_DAYS:-7}"
}

# ============================================================================
# HMAC Signing
# ============================================================================

# Generate HMAC signature if secret is set
generate_hmac() {
    local payload="$1"
    local timestamp="$2"

    if [[ -n "${REQUEST_HMAC_SECRET:-}" ]]; then
        local signature_payload="${timestamp}.${payload}"
        echo -n "$signature_payload" | openssl dgst -sha256 -hmac "$REQUEST_HMAC_SECRET" -binary | base64
    else
        echo ""
    fi
}

# ============================================================================
# HTTP Request Functions
# ============================================================================

# Make authenticated GET request
http_get() {
    local path="$1"
    local url="${GATEWAY_URL}${path}"
    local timestamp
    timestamp="$(date +%s)"

    local headers=()
    headers+=(-H "Content-Type: application/json")

    if [[ -n "${CLERK_JWT:-}" ]]; then
        headers+=(-H "Authorization: Bearer ${CLERK_JWT}")
    fi

    if [[ -n "${REQUEST_HMAC_SECRET:-}" ]]; then
        local signature
        signature=$(generate_hmac "" "$timestamp")
        headers+=(-H "X-Orion-Timestamp: ${timestamp}")
        headers+=(-H "X-Orion-Signature: ${signature}")
    fi

    curl -sS -w "\n%{http_code}" "${headers[@]}" "$url"
}

# Make authenticated POST request
http_post() {
    local path="$1"
    local body="$2"
    local url="${GATEWAY_URL}${path}"
    local timestamp
    timestamp="$(date +%s)"

    local headers=()
    headers+=(-H "Content-Type: application/json")

    if [[ -n "${CLERK_JWT:-}" ]]; then
        headers+=(-H "Authorization: Bearer ${CLERK_JWT}")
    fi

    if [[ -n "${REQUEST_HMAC_SECRET:-}" ]]; then
        local signature
        signature=$(generate_hmac "$body" "$timestamp")
        headers+=(-H "X-Orion-Timestamp: ${timestamp}")
        headers+=(-H "X-Orion-Signature: ${signature}")
    fi

    curl -sS -w "\n%{http_code}" "${headers[@]}" -d "$body" "$url"
}

# Make admin authenticated GET request
http_admin_get() {
    local path="$1"
    local url="${GATEWAY_URL}${path}"

    if [[ -z "${ADMIN_API_KEY:-}" ]]; then
        fail "ADMIN_API_KEY not set"
        return 1
    fi

    curl -sS -w "\n%{http_code}" \
        -H "Content-Type: application/json" \
        -H "X-Admin-Key: ${ADMIN_API_KEY}" \
        "$url"
}

# Make admin authenticated POST request
http_admin_post() {
    local path="$1"
    local body="$2"
    local url="${GATEWAY_URL}${path}"

    if [[ -z "${ADMIN_API_KEY:-}" ]]; then
        fail "ADMIN_API_KEY not set"
        return 1
    fi

    curl -sS -w "\n%{http_code}" \
        -H "Content-Type: application/json" \
        -H "X-Admin-Key: ${ADMIN_API_KEY}" \
        -d "$body" \
        "$url"
}

# Admin request with JSON body (alias for consistency)
admin_req_json() {
    local method="$1"
    local path="$2"
    local body="${3:-}"

    if [[ "$method" == "GET" ]]; then
        http_admin_get "$path"
    elif [[ "$method" == "POST" ]]; then
        http_admin_post "$path" "$body"
    else
        fail "Unsupported method: $method"
        return 1
    fi
}

# ============================================================================
# Response Parsing
# ============================================================================

# Parse response - extracts body and status code
parse_response() {
    local response="$1"
    local status_code
    local body

    # Last line is status code
    status_code=$(echo "$response" | tail -n1)
    # Everything except last line is body
    body=$(echo "$response" | sed '$d')

    echo "$body"
    return "$status_code" 2>/dev/null || echo "$status_code"
}

# Get HTTP status from response
get_status() {
    local response="$1"
    echo "$response" | tail -n1
}

# Get body from response
get_body() {
    local response="$1"
    echo "$response" | sed '$d'
}

# Check if status code is successful (2xx)
is_success() {
    local status="$1"
    [[ "$status" =~ ^2[0-9][0-9]$ ]]
}

# ============================================================================
# Assertions
# ============================================================================

# Assert status code
assert_status() {
    local expected="$1"
    local actual="$2"
    local step_name="${3:-}"

    if [[ "$expected" != "$actual" ]]; then
        fail "Expected status $expected, got $actual"
        if [[ -n "$step_name" ]]; then
            echo -e "  ${RED}Step: $step_name${NC}"
        fi
        return 1
    fi
    return 0
}

# Assert JSON field exists
assert_json_field() {
    local json="$1"
    local field="$2"

    if ! echo "$json" | jq -e ".$field" > /dev/null 2>&1; then
        fail "JSON field '$field' not found"
        return 1
    fi
    return 0
}

# Assert JSON field equals value
assert_json_equals() {
    local json="$1"
    local field="$2"
    local expected="$3"

    local actual
    actual=$(echo "$json" | jq -r ".$field")

    if [[ "$actual" != "$expected" ]]; then
        fail "Expected $field='$expected', got '$actual'"
        return 1
    fi
    return 0
}

# ============================================================================
# Utility Functions
# ============================================================================

# Print step header
print_step() {
    local step_num="$1"
    local step_name="$2"

    echo ""
    echo -e "${BLUE}======================================================================${NC}"
    echo -e "${BLUE}Step $step_num: $step_name${NC}"
    echo -e "${BLUE}======================================================================${NC}"
}

# Print success message (legacy - use ok() instead)
print_success() {
    local message="$1"
    echo -e "${GREEN}[PASS]${NC} $message"
}

# Print failure message (legacy - use fail() instead)
print_failure() {
    local message="$1"
    echo -e "${RED}[FAIL]${NC} $message"
}

# Print info message (legacy - use info() instead)
print_info() {
    local message="$1"
    echo -e "${YELLOW}[INFO]${NC} $message"
}

# Generate UUID
generate_uuid() {
    if command -v uuidgen &> /dev/null; then
        uuidgen | tr '[:upper:]' '[:lower:]'
    else
        cat /proc/sys/kernel/random/uuid 2>/dev/null || \
            python3 -c "import uuid; print(uuid.uuid4())"
    fi
}

# Alias for generate_uuid
uuid() {
    generate_uuid
}

# Get current ISO timestamp
get_iso_timestamp() {
    date -u +%Y-%m-%dT%H:%M:%SZ
}

# Get current Unix timestamp in milliseconds
now() {
    python3 -c "import time; print(int(time.time() * 1000))"
}

# Alias for http_post with JSON
req_json() {
    local method="$1"
    local path="$2"
    local body="${3:-}"

    if [[ "$method" == "GET" ]]; then
        http_get "$path"
    elif [[ "$method" == "POST" ]]; then
        http_post "$path" "$body"
    else
        fail "Unsupported method: $method"
        return 1
    fi
}

# ============================================================================
# Export Functions
# ============================================================================

export -f ok fail warn info
export -f init_state_dir store_event_id get_event_ids get_event_count
export -f load_env generate_hmac
export -f http_get http_post http_admin_get http_admin_post admin_req_json
export -f parse_response get_status get_body is_success
export -f assert_status assert_json_field assert_json_equals
export -f print_step print_success print_failure print_info
export -f generate_uuid uuid get_iso_timestamp now req_json
