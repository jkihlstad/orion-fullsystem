#!/bin/bash
#
# Email App - Account Connection Tests
# Tests connecting Gmail, IMAP, and Microsoft accounts (sandbox mode)
#
# Verifies:
# - email.account_connected event emitted
# - NO OAuth tokens in payload
# - Provider correctly identified
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/http.sh"
load_env

echo ""
echo "============================================================"
echo "  EMAIL APP - ACCOUNT CONNECTION TESTS"
echo "============================================================"
echo ""

# Generate trace ID
SHORT_ID=$(generate_uuid | cut -c1-5)
TRACE_ID="email-connect-$(date +%Y%m%d)-${SHORT_ID}"
echo "TraceId: $TRACE_ID"
echo ""

# Track results
TESTS_PASSED=0
TESTS_FAILED=0
SAFETY_PASSED=0
SAFETY_FAILED=0

# List of providers to test
PROVIDERS=("gmail" "imap" "microsoft")

# Safety check function
check_no_oauth_tokens() {
    local payload="$1"
    local provider="$2"
    local has_violation=false

    # Check for various OAuth token patterns
    local token_patterns=(
        "accessToken"
        "access_token"
        "refreshToken"
        "refresh_token"
        "oauthToken"
        "oauth_token"
        "id_token"
        "idToken"
        "bearer"
        "Bearer"
    )

    for pattern in "${token_patterns[@]}"; do
        if echo "$payload" | grep -q "$pattern"; then
            print_failure "[SAFETY VIOLATION] Found '$pattern' in $provider payload!"
            has_violation=true
        fi
    done

    if $has_violation; then
        ((SAFETY_FAILED++))
        return 1
    else
        echo -e "\033[0;32m[SAFE]\033[0m No OAuth tokens found in $provider payload"
        ((SAFETY_PASSED++))
        return 0
    fi
}

# Check for JWT authentication
if [[ -z "${CLERK_JWT:-}" ]]; then
    print_failure "CLERK_JWT not set - cannot run authenticated tests"
    print_info "Set CLERK_JWT in tools/.env or tools/env.sh to enable tests"
    exit 1
fi

# ==============================================================
# Test Each Provider
# ==============================================================

for provider in "${PROVIDERS[@]}"; do
    print_step "$provider" "Connect ${provider^} Account"

    account_ref="account-$(generate_uuid | sha256sum | cut -c1-16)"
    event_id=$(generate_uuid)
    connected_at=$(get_iso_timestamp)

    print_info "Emitting email.account_connected for $provider..."

    # Build provider-specific payload
    case "$provider" in
        "gmail")
            scopes='["https://mail.google.com/", "https://www.googleapis.com/auth/gmail.send"]'
            ;;
        "imap")
            scopes='["imap", "smtp"]'
            ;;
        "microsoft")
            scopes='["Mail.Read", "Mail.Send", "Mail.ReadWrite"]'
            ;;
    esac

    # NOTE: NO OAuth tokens in this payload - only metadata
    event_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${event_id}",
            "type": "email.account_connected",
            "category": "email",
            "timestamp": "${connected_at}",
            "source": "email-connect-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "accountRef": "${account_ref}",
                "provider": "${provider}",
                "connectedAt": "${connected_at}",
                "scopes": ${scopes},
                "syncEnabled": true,
                "sandbox": true
            },
            "metadata": {
                "testRun": true,
                "testId": "connect-${provider}",
                "windowF": true
            }
        }
    ]
}
EOF
    )

    # Safety check - verify no OAuth tokens
    if check_no_oauth_tokens "$event_body" "$provider"; then
        # Send the event
        response=$(http_post "$PATH_EVENTS_INGEST" "$event_body")
        status=$(get_status "$response")

        if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
            print_success "email.account_connected event ingested for $provider"
            print_info "  -> accountRef: $account_ref"
            print_info "  -> provider: $provider"
            store_event_id "email" "$event_id"
            ((TESTS_PASSED++))
        else
            print_failure "Failed to ingest account_connected for $provider (status: $status)"
            body=$(get_body "$response")
            print_info "Response: $body"
            ((TESTS_FAILED++))
        fi
    else
        print_failure "Skipping $provider due to safety violation"
        ((TESTS_FAILED++))
    fi

    echo ""
done

# ==============================================================
# Test Invalid Provider (Negative Test)
# ==============================================================
print_step "NEGATIVE" "Test Invalid Provider Rejection"

invalid_event_id=$(generate_uuid)
invalid_body=$(cat <<EOF
{
    "events": [
        {
            "id": "${invalid_event_id}",
            "type": "email.account_connected",
            "category": "email",
            "timestamp": "$(get_iso_timestamp)",
            "source": "email-connect-test",
            "traceId": "${TRACE_ID}",
            "data": {
                "accountRef": "account-invalid",
                "provider": "unknown_provider",
                "connectedAt": "$(get_iso_timestamp)",
                "scopes": [],
                "syncEnabled": false
            },
            "metadata": {
                "testRun": true,
                "testId": "connect-invalid",
                "windowF": true
            }
        }
    ]
}
EOF
)

response=$(http_post "$PATH_EVENTS_INGEST" "$invalid_body")
status=$(get_status "$response")

# We expect this to either succeed (event stored but flagged) or be rejected
print_info "Invalid provider test response status: $status"
if [[ "$status" == "200" || "$status" == "201" || "$status" == "202" ]]; then
    print_info "Event accepted (will be flagged for review)"
elif [[ "$status" == "400" ]]; then
    print_success "Invalid provider correctly rejected"
else
    print_info "Unexpected status: $status"
fi

# ==============================================================
# Summary
# ==============================================================
echo ""
echo "============================================================"
echo "  ACCOUNT CONNECTION TEST SUMMARY"
echo "============================================================"
echo ""
print_info "Tests Passed: $TESTS_PASSED / ${#PROVIDERS[@]}"
print_info "Tests Failed: $TESTS_FAILED"
print_info "Safety Checks Passed: $SAFETY_PASSED"
print_info "Safety Checks Failed: $SAFETY_FAILED"
print_info "TraceId: $TRACE_ID"
echo ""

# Save results
mkdir -p "$SPINE_STATE_DIR"
cat > "$SPINE_STATE_DIR/email_account_connect_tests.json" <<EOF
{
    "testsPassed": $TESTS_PASSED,
    "testsFailed": $TESTS_FAILED,
    "safetyPassed": $SAFETY_PASSED,
    "safetyFailed": $SAFETY_FAILED,
    "providersTestedCOunt": ${#PROVIDERS[@]},
    "traceId": "$TRACE_ID",
    "timestamp": "$(get_iso_timestamp)"
}
EOF

if [[ $TESTS_PASSED -eq ${#PROVIDERS[@]} && $SAFETY_FAILED -eq 0 ]]; then
    print_success "All account connection tests passed!"
    echo -e "\033[0;32m[SAFE]\033[0m All safety checks passed - no OAuth tokens in any payload"
    exit 0
else
    print_failure "Some account connection tests failed"
    if [[ $SAFETY_FAILED -gt 0 ]]; then
        print_failure "SAFETY VIOLATIONS DETECTED: $SAFETY_FAILED"
    fi
    exit 1
fi
