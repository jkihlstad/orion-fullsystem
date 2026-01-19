#!/bin/bash
# HMAC Signing Functions for Orion Golden Spine Tests
# Provides request authentication via HMAC-SHA256 signatures

set -euo pipefail

# Generate HMAC-SHA256 signature
# Usage: hmac_sign <payload> <timestamp>
# Returns: Base64-encoded HMAC signature
hmac_sign() {
    local payload="${1:-}"
    local timestamp="$2"
    local secret="${REQUEST_HMAC_SECRET:-}"

    if [[ -z "$secret" ]]; then
        echo ""
        return 0
    fi

    local signature_payload="${timestamp}.${payload}"
    echo -n "$signature_payload" | openssl dgst -sha256 -hmac "$secret" -binary | base64
}

# Generate HMAC signature with hex output
# Usage: hmac_sign_hex <payload> <timestamp>
# Returns: Hex-encoded HMAC signature
hmac_sign_hex() {
    local payload="${1:-}"
    local timestamp="$2"
    local secret="${REQUEST_HMAC_SECRET:-}"

    if [[ -z "$secret" ]]; then
        echo ""
        return 0
    fi

    local signature_payload="${timestamp}.${payload}"
    echo -n "$signature_payload" | openssl dgst -sha256 -hmac "$secret" | sed 's/^.* //'
}

# Verify HMAC signature
# Usage: hmac_verify <payload> <timestamp> <signature>
# Returns: 0 if valid, 1 if invalid
hmac_verify() {
    local payload="${1:-}"
    local timestamp="$2"
    local signature="$3"
    local secret="${REQUEST_HMAC_SECRET:-}"

    if [[ -z "$secret" ]]; then
        echo "Warning: REQUEST_HMAC_SECRET not set, skipping verification" >&2
        return 0
    fi

    local expected
    expected=$(hmac_sign "$payload" "$timestamp")

    if [[ "$expected" == "$signature" ]]; then
        return 0
    else
        return 1
    fi
}

# Generate timestamp for HMAC signing
# Usage: hmac_timestamp
# Returns: Unix timestamp
hmac_timestamp() {
    date +%s
}

# Check if HMAC signing is enabled
# Usage: hmac_enabled
# Returns: 0 if enabled, 1 if disabled
hmac_enabled() {
    [[ -n "${REQUEST_HMAC_SECRET:-}" ]]
}

# Build HMAC headers for curl
# Usage: hmac_headers <payload>
# Returns: Array of header arguments for curl
hmac_headers() {
    local payload="${1:-}"

    if ! hmac_enabled; then
        return 0
    fi

    local timestamp
    timestamp=$(hmac_timestamp)

    local signature
    signature=$(hmac_sign "$payload" "$timestamp")

    echo "-H"
    echo "X-Orion-Timestamp: ${timestamp}"
    echo "-H"
    echo "X-Orion-Signature: ${signature}"
}

# Export functions
export -f hmac_sign hmac_sign_hex hmac_verify hmac_timestamp hmac_enabled hmac_headers
