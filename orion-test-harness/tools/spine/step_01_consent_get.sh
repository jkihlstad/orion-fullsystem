#!/bin/bash
# Step 01: Get Consent Settings
# Retrieves the current consent settings for the authenticated user

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/http.sh"
load_env

print_step "01" "Get Consent Settings"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - cannot test authenticated endpoints"
    exit 1
fi

print_info "Fetching consent settings from ${PATH_CONSENT_GET}"

# Make consent get request
response=$(http_get "$PATH_CONSENT_GET")
status=$(get_status "$response")
body=$(get_body "$response")

# Validate response
if ! assert_status "200" "$status" "Consent Get"; then
    print_failure "Consent get failed with status $status"
    echo "Response: $body"
    exit 1
fi

# Validate response structure
if ! echo "$body" | jq -e '.' > /dev/null 2>&1; then
    print_failure "Response is not valid JSON"
    echo "Response: $body"
    exit 1
fi

# Check for consent fields
if echo "$body" | jq -e '.consent' > /dev/null 2>&1; then
    consent_data=$(echo "$body" | jq '.consent')
    print_success "Consent data retrieved successfully"
    print_info "Consent settings: $(echo "$consent_data" | jq -c '.')"
elif echo "$body" | jq -e '.categories' > /dev/null 2>&1; then
    # Alternative consent structure
    categories=$(echo "$body" | jq '.categories')
    print_success "Consent categories retrieved successfully"
    print_info "Categories: $(echo "$categories" | jq -c '.')"
else
    # Might just return the consent object directly
    print_success "Consent response received"
    print_info "Response: $(echo "$body" | jq -c '.')"
fi

# Store consent status for later verification
echo "$body" > "$SPINE_STATE_DIR/consent_settings.json"

print_success "Step 01 complete"
exit 0
