#!/bin/bash
#
# Browser Extension Triage Script
# Quick diagnostics for common issues
#

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Configuration
GATEWAY_URL="${GATEWAY_URL:-http://localhost:3001}"

echo "========================================"
echo "Browser Extension Triage"
echo "========================================"
echo ""
echo "Running diagnostic checks..."
echo ""

# Track issues
ISSUES_FOUND=0

issue() {
    echo "[ISSUE] $1"
    ((ISSUES_FOUND++))
}

ok() {
    echo "[OK] $1"
}

warn() {
    echo "[WARN] $1"
}

# ==========================================
# Check 1: Environment Configuration
# ==========================================
echo "----------------------------------------"
echo "Check 1: Environment Configuration"
echo "----------------------------------------"

echo "GATEWAY_URL: ${GATEWAY_URL:-'(not set)'}"

if [ -z "$GATEWAY_URL" ]; then
    issue "GATEWAY_URL not set"
    echo "  Fix: export GATEWAY_URL='http://localhost:3001'"
else
    ok "GATEWAY_URL is set"
fi

if [ -z "$CLERK_JWT" ]; then
    issue "CLERK_JWT not set"
    echo "  Fix: export CLERK_JWT='your-jwt-token'"
else
    # Check JWT format (should be 3 parts separated by dots)
    JWT_PARTS=$(echo "$CLERK_JWT" | tr '.' '\n' | wc -l | tr -d ' ')
    if [ "$JWT_PARTS" -eq 3 ]; then
        ok "CLERK_JWT is set and has valid format"
    else
        warn "CLERK_JWT may not be a valid JWT format"
    fi
fi

echo ""

# ==========================================
# Check 2: Gateway Health
# ==========================================
echo "----------------------------------------"
echo "Check 2: Gateway Health"
echo "----------------------------------------"

HEALTH_RESPONSE=$(curl -s --connect-timeout 5 "$GATEWAY_URL/health" 2>/dev/null || echo "FAILED")

if [ "$HEALTH_RESPONSE" = "FAILED" ]; then
    issue "Cannot connect to gateway at $GATEWAY_URL"
    echo "  Possible causes:"
    echo "    - Gateway not running"
    echo "    - Wrong URL"
    echo "    - Network/firewall issue"
elif echo "$HEALTH_RESPONSE" | grep -qi "ok\|healthy\|success"; then
    ok "Gateway is healthy"
    echo "  Response: $HEALTH_RESPONSE"
else
    warn "Gateway responded but status unclear"
    echo "  Response: $HEALTH_RESPONSE"
fi

echo ""

# ==========================================
# Check 3: JWT Validity
# ==========================================
echo "----------------------------------------"
echo "Check 3: JWT Validity"
echo "----------------------------------------"

if [ -n "$CLERK_JWT" ]; then
    # Try to decode JWT payload (middle part)
    JWT_PAYLOAD=$(echo "$CLERK_JWT" | cut -d'.' -f2 2>/dev/null)

    if [ -n "$JWT_PAYLOAD" ]; then
        # Add padding if needed and decode
        DECODED=$(echo "$JWT_PAYLOAD" | base64 -d 2>/dev/null || echo "")

        if [ -n "$DECODED" ]; then
            # Check expiration
            EXP=$(echo "$DECODED" | grep -o '"exp":[0-9]*' | cut -d':' -f2)

            if [ -n "$EXP" ]; then
                NOW=$(date +%s)
                if [ "$EXP" -lt "$NOW" ]; then
                    issue "JWT has expired"
                    echo "  Expired at: $(date -r "$EXP" 2>/dev/null || date --date="@$EXP" 2>/dev/null || echo "$EXP")"
                    echo "  Fix: Get a fresh JWT from Clerk"
                else
                    ok "JWT is not expired"
                    EXPIRES_IN=$((EXP - NOW))
                    echo "  Expires in: $((EXPIRES_IN / 60)) minutes"
                fi
            else
                warn "Could not extract expiration from JWT"
            fi
        else
            warn "Could not decode JWT payload"
        fi
    fi
else
    echo "Skipping - CLERK_JWT not set"
fi

echo ""

# ==========================================
# Check 4: Test Event Ingestion
# ==========================================
echo "----------------------------------------"
echo "Check 4: Test Event Ingestion"
echo "----------------------------------------"

if [ -n "$CLERK_JWT" ]; then
    echo "Sending test event..."

    TEST_RESPONSE=$(curl -s -X POST "$GATEWAY_URL/v1/events/ingest" \
        -H "Authorization: Bearer $CLERK_JWT" \
        -H "Content-Type: application/json" \
        --connect-timeout 10 \
        -d '{
            "eventType": "browser.test_ping",
            "timestamp": "'$(date -u +"%Y-%m-%dT%H:%M:%SZ")'",
            "payload": {
                "test": true,
                "source": "triage-script"
            }
        }' 2>/dev/null || echo "FAILED")

    if [ "$TEST_RESPONSE" = "FAILED" ]; then
        issue "Event ingestion request failed"
    elif echo "$TEST_RESPONSE" | grep -qi "success\|ok\|created\|eventId"; then
        ok "Event ingestion working"
        echo "  Response: $TEST_RESPONSE"
    elif echo "$TEST_RESPONSE" | grep -qi "unauthorized\|401"; then
        issue "Authentication failed (401)"
        echo "  Fix: Check CLERK_JWT is valid and not expired"
    elif echo "$TEST_RESPONSE" | grep -qi "forbidden\|403"; then
        issue "Authorization failed (403)"
        echo "  Fix: Check user has permission to ingest events"
    elif echo "$TEST_RESPONSE" | grep -qi "not found\|404"; then
        issue "Endpoint not found (404)"
        echo "  Fix: Check GATEWAY_URL is correct"
        echo "  Expected: $GATEWAY_URL/v1/events/ingest"
    else
        warn "Unexpected response"
        echo "  Response: $TEST_RESPONSE"
    fi
else
    echo "Skipping - CLERK_JWT not set"
fi

echo ""

# ==========================================
# Check 5: Event Type Registration
# ==========================================
echo "----------------------------------------"
echo "Check 5: Event Type Registration"
echo "----------------------------------------"

if [ -n "$CLERK_JWT" ]; then
    # Try to check registered event types
    TYPES_RESPONSE=$(curl -s "$GATEWAY_URL/v1/event-types?prefix=browser." \
        -H "Authorization: Bearer $CLERK_JWT" \
        --connect-timeout 5 2>/dev/null || echo "FAILED")

    if [ "$TYPES_RESPONSE" = "FAILED" ]; then
        warn "Could not check event types (endpoint may not exist)"
    elif echo "$TYPES_RESPONSE" | grep -q "browser."; then
        ok "Browser event types are registered"
    else
        warn "No browser.* event types found"
        echo "  This may be normal if types are auto-created"
    fi
else
    echo "Skipping - CLERK_JWT not set"
fi

echo ""

# ==========================================
# Check 6: Extension-Specific Checks
# ==========================================
echo "----------------------------------------"
echo "Check 6: Extension Status (Manual)"
echo "----------------------------------------"
echo ""
echo "Please verify manually:"
echo ""
echo "Chrome Extension:"
echo "  1. Go to chrome://extensions"
echo "  2. Find 'Orion' extension"
echo "  3. Verify it is enabled"
echo "  4. Check for any error badges"
echo "  5. Click 'Service Worker' to check for console errors"
echo ""
echo "Safari Extension:"
echo "  1. Safari > Preferences > Extensions"
echo "  2. Verify Orion extension is enabled"
echo "  3. Check for permission issues"
echo ""

# ==========================================
# Summary
# ==========================================
echo "========================================"
echo "Triage Summary"
echo "========================================"
echo ""

if [ "$ISSUES_FOUND" -eq 0 ]; then
    echo "No critical issues found!"
    echo ""
    echo "If events still aren't appearing:"
    echo "  1. Check browser extension console for errors"
    echo "  2. Verify extension is signed in"
    echo "  3. Try disabling and re-enabling extension"
    echo "  4. Check Dashboard filters"
else
    echo "Issues found: $ISSUES_FOUND"
    echo ""
    echo "Please address the [ISSUE] items above."
fi

echo ""

# ==========================================
# Quick Fixes
# ==========================================
echo "----------------------------------------"
echo "Quick Fixes"
echo "----------------------------------------"
echo ""
echo "1. Reset CLERK_JWT:"
echo "   - Log into Orion Dashboard"
echo "   - Open DevTools > Application > Cookies"
echo "   - Copy the JWT token"
echo "   - export CLERK_JWT='<token>'"
echo ""
echo "2. Test connectivity:"
echo "   curl -v $GATEWAY_URL/health"
echo ""
echo "3. Check extension logs:"
echo "   Chrome: chrome://extensions > Service Worker"
echo "   Safari: Develop > Web Extension Background Pages"
echo ""
echo "4. Full reset:"
echo "   - Disable extension"
echo "   - Clear extension storage"
echo "   - Re-enable and sign in"
echo ""
echo "========================================"
