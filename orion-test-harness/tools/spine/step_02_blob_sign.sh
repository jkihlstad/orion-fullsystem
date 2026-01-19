#!/bin/bash
# Step 02: Test Blob Signing
# Tests the blob upload signing endpoint

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/http.sh"
load_env

print_step "02" "Test Blob Signing"

if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - cannot test authenticated endpoints"
    exit 1
fi

print_info "Testing blob signing at ${PATH_BLOBS_SIGN}"

# Create a test blob signing request
blob_id=$(generate_uuid)
request_body=$(cat <<EOF
{
    "blobId": "${blob_id}",
    "contentType": "application/json",
    "contentLength": 1024,
    "filename": "test-spine-data.json"
}
EOF
)

print_info "Request blob ID: $blob_id"

# Make blob sign request
response=$(http_post "$PATH_BLOBS_SIGN" "$request_body")
status=$(get_status "$response")
body=$(get_body "$response")

# Validate response
if ! assert_status "200" "$status" "Blob Sign"; then
    # 201 is also acceptable for some implementations
    if ! assert_status "201" "$status" "Blob Sign"; then
        print_failure "Blob sign failed with status $status"
        echo "Response: $body"
        exit 1
    fi
fi

# Validate response structure
if ! echo "$body" | jq -e '.' > /dev/null 2>&1; then
    print_failure "Response is not valid JSON"
    echo "Response: $body"
    exit 1
fi

# Check for signed URL or upload URL
if echo "$body" | jq -e '.signedUrl' > /dev/null 2>&1; then
    signed_url=$(echo "$body" | jq -r '.signedUrl')
    print_success "Signed URL received"
    print_info "URL prefix: ${signed_url:0:60}..."
elif echo "$body" | jq -e '.uploadUrl' > /dev/null 2>&1; then
    upload_url=$(echo "$body" | jq -r '.uploadUrl')
    print_success "Upload URL received"
    print_info "URL prefix: ${upload_url:0:60}..."
elif echo "$body" | jq -e '.url' > /dev/null 2>&1; then
    url=$(echo "$body" | jq -r '.url')
    print_success "URL received"
    print_info "URL prefix: ${url:0:60}..."
else
    print_failure "No signed URL found in response"
    echo "Response: $body"
    exit 1
fi

# Store blob info for reference
echo "$body" > "$SPINE_STATE_DIR/blob_sign_response.json"
echo "$blob_id" > "$SPINE_STATE_DIR/test_blob_id"

print_success "Step 02 complete"
exit 0
