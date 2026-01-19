#!/bin/bash
# Step 00: Health Check
# Verifies the Gateway API is reachable and healthy

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/http.sh"
load_env

print_step "00" "Health Check"

print_info "Checking gateway health at ${GATEWAY_URL}${PATH_HEALTH}"

# Make health check request
response=$(http_get "$PATH_HEALTH")
status=$(get_status "$response")
body=$(get_body "$response")

# Validate response
if ! assert_status "200" "$status" "Health Check"; then
    print_failure "Gateway health check failed with status $status"
    echo "Response: $body"
    exit 1
fi

# Check for healthy status in response
if echo "$body" | jq -e '.status' > /dev/null 2>&1; then
    health_status=$(echo "$body" | jq -r '.status')
    if [[ "$health_status" == "healthy" || "$health_status" == "ok" ]]; then
        print_success "Gateway is healthy (status: $health_status)"
    else
        print_failure "Gateway status: $health_status"
        exit 1
    fi
else
    # Some health endpoints just return 200 with minimal body
    print_success "Gateway responded with 200 OK"
fi

# Store health check timestamp
echo "$(get_iso_timestamp)" > "$SPINE_STATE_DIR/health_checked"

print_success "Step 00 complete"
exit 0
