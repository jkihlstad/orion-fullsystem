#!/bin/bash
# JWT Parsing Utilities for Orion Golden Spine Tests
# Provides JWT decoding and validation functions

set -euo pipefail

# Decode base64url to base64
# Usage: base64url_decode <input>
base64url_decode() {
    local input="$1"
    # Replace URL-safe characters with standard base64
    local output="${input//-/+}"
    output="${output//_//}"

    # Add padding if needed
    local pad=$((4 - ${#output} % 4))
    if [[ $pad -lt 4 ]]; then
        output="${output}$(printf '=%.0s' $(seq 1 $pad))"
    fi

    echo "$output" | base64 -d 2>/dev/null
}

# Extract JWT header
# Usage: jwt_header <token>
# Returns: JSON header
jwt_header() {
    local token="$1"
    local header_b64
    header_b64=$(echo "$token" | cut -d. -f1)
    base64url_decode "$header_b64"
}

# Extract JWT payload
# Usage: jwt_payload <token>
# Returns: JSON payload
jwt_payload() {
    local token="$1"
    local payload_b64
    payload_b64=$(echo "$token" | cut -d. -f2)
    base64url_decode "$payload_b64"
}

# Get specific claim from JWT
# Usage: jwt_claim <token> <claim>
# Returns: Claim value
jwt_claim() {
    local token="$1"
    local claim="$2"

    jwt_payload "$token" | jq -r ".$claim // empty"
}

# Get JWT expiration time
# Usage: jwt_exp <token>
# Returns: Unix timestamp of expiration
jwt_exp() {
    local token="$1"
    jwt_claim "$token" "exp"
}

# Get JWT issued at time
# Usage: jwt_iat <token>
# Returns: Unix timestamp of issuance
jwt_iat() {
    local token="$1"
    jwt_claim "$token" "iat"
}

# Get JWT subject
# Usage: jwt_sub <token>
# Returns: Subject claim
jwt_sub() {
    local token="$1"
    jwt_claim "$token" "sub"
}

# Check if JWT is expired
# Usage: jwt_is_expired <token>
# Returns: 0 if expired, 1 if valid
jwt_is_expired() {
    local token="$1"
    local exp
    exp=$(jwt_exp "$token")

    if [[ -z "$exp" ]]; then
        echo "Warning: JWT has no exp claim" >&2
        return 1
    fi

    local now
    now=$(date +%s)

    if [[ "$now" -ge "$exp" ]]; then
        return 0  # Expired
    else
        return 1  # Not expired
    fi
}

# Get seconds until JWT expires
# Usage: jwt_expires_in <token>
# Returns: Seconds until expiration (negative if expired)
jwt_expires_in() {
    local token="$1"
    local exp
    exp=$(jwt_exp "$token")

    if [[ -z "$exp" ]]; then
        echo "0"
        return
    fi

    local now
    now=$(date +%s)

    echo $((exp - now))
}

# Check if JWT will expire within threshold
# Usage: jwt_expires_within <token> <seconds>
# Returns: 0 if expires within threshold, 1 otherwise
jwt_expires_within() {
    local token="$1"
    local threshold="${2:-300}"  # Default 5 minutes

    local expires_in
    expires_in=$(jwt_expires_in "$token")

    if [[ "$expires_in" -le "$threshold" ]]; then
        return 0
    else
        return 1
    fi
}

# Validate JWT structure
# Usage: jwt_validate_structure <token>
# Returns: 0 if valid structure, 1 if invalid
jwt_validate_structure() {
    local token="$1"

    # Check for 3 parts separated by dots
    local parts
    parts=$(echo "$token" | tr '.' '\n' | wc -l)

    if [[ "$parts" -ne 3 ]]; then
        echo "Error: JWT must have 3 parts, found $parts" >&2
        return 1
    fi

    # Try to decode header and payload
    if ! jwt_header "$token" | jq . > /dev/null 2>&1; then
        echo "Error: Invalid JWT header" >&2
        return 1
    fi

    if ! jwt_payload "$token" | jq . > /dev/null 2>&1; then
        echo "Error: Invalid JWT payload" >&2
        return 1
    fi

    return 0
}

# Pretty print JWT info
# Usage: jwt_info <token>
jwt_info() {
    local token="$1"

    echo "=== JWT Header ==="
    jwt_header "$token" | jq . 2>/dev/null || echo "(invalid)"

    echo ""
    echo "=== JWT Payload ==="
    jwt_payload "$token" | jq . 2>/dev/null || echo "(invalid)"

    echo ""
    echo "=== Expiration ==="
    local exp
    exp=$(jwt_exp "$token")
    if [[ -n "$exp" ]]; then
        echo "Expires: $(date -r "$exp" 2>/dev/null || date -d "@$exp" 2>/dev/null || echo "$exp")"
        local expires_in
        expires_in=$(jwt_expires_in "$token")
        if [[ "$expires_in" -lt 0 ]]; then
            echo "Status: EXPIRED (${expires_in}s ago)"
        else
            echo "Status: Valid (expires in ${expires_in}s)"
        fi
    else
        echo "No expiration claim"
    fi
}

# Check JWT and warn if expiring soon
# Usage: jwt_check_expiry <token> [warn_threshold_seconds]
# Returns: 0 if ok, 1 if expired, 2 if expiring soon
jwt_check_expiry() {
    local token="$1"
    local warn_threshold="${2:-300}"  # Default 5 minutes

    if jwt_is_expired "$token"; then
        return 1
    fi

    if jwt_expires_within "$token" "$warn_threshold"; then
        return 2
    fi

    return 0
}

# Export functions
export -f base64url_decode jwt_header jwt_payload jwt_claim
export -f jwt_exp jwt_iat jwt_sub
export -f jwt_is_expired jwt_expires_in jwt_expires_within
export -f jwt_validate_structure jwt_info jwt_check_expiry
