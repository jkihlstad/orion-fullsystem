# Smoke Test Troubleshooting Guide

This document provides detailed failure-to-fix mappings for common issues encountered during Dashboard + Gateway smoke tests.

---

## Authentication Issues

### 401 Unauthorized on /consent/get

**Symptom:**
```
curl: (22) The requested URL returned error: 401
```
or
```json
{"error": "Unauthorized", "message": "Invalid token"}
```

**Likely Causes:**
1. JWT issuer mismatch between Clerk and Gateway configuration
2. JWT has expired
3. Wrong JWT token being used
4. Gateway not configured to accept Clerk tokens

**Fixes:**

1. **Verify JWT issuer matches Gateway config:**
   ```bash
   # Decode JWT to see issuer (middle section is payload)
   echo "$CLERK_JWT" | cut -d. -f2 | base64 -d 2>/dev/null | jq .iss

   # Compare with Gateway's expected issuer in config
   ```

2. **Check JWT expiration:**
   ```bash
   echo "$CLERK_JWT" | cut -d. -f2 | base64 -d 2>/dev/null | jq '.exp'
   # Compare with current Unix timestamp
   date +%s
   ```

3. **Refresh the JWT token:**
   - Get a fresh token from Clerk Dashboard or via Clerk SDK
   - Export the new token: `export CLERK_JWT="<new-token>"`

4. **Verify Gateway Clerk configuration:**
   - Check `CLERK_ISSUER_URL` or similar env var in Gateway
   - Ensure it matches your Clerk application's issuer

---

## Event Ingestion Issues

### /events/ingest Returns 200 But Event Not Listed

**Symptom:**
- Ingest request succeeds (HTTP 200)
- Subsequent list request doesn't show the event

**Likely Causes:**
1. Endpoint version mismatch (e.g., `/v1/` vs `/v2/`)
2. Event stored but query filters exclude it
3. Different databases for ingest vs query
4. Async processing delay

**Fixes:**

1. **Verify endpoint versions match:**
   ```bash
   # Both should use same version prefix
   curl "${GATEWAY_URL}/v1/events/ingest" ...
   curl "${GATEWAY_URL}/v1/events/list" ...
   ```

2. **Check with broader query:**
   ```bash
   curl -sS "${GATEWAY_URL}/v1/events/list?limit=100" \
     -H "Authorization: Bearer $CLERK_JWT" | jq '.events | length'
   ```

3. **Wait and retry (for async processing):**
   ```bash
   sleep 5
   ./verify_smoke_in_dashboard.sh
   ```

4. **Check Gateway logs for processing errors:**
   ```bash
   # If using Docker
   docker logs orion-gateway 2>&1 | tail -50
   ```

---

## Dashboard Issues

### Dashboard Empty But CLI Works

**Symptom:**
- CLI smoke tests pass
- Dashboard Events/Activity page shows no events

**Likely Causes:**
1. Dashboard pointing to different Gateway URL
2. Dashboard using different API endpoint
3. CORS blocking Dashboard requests
4. Dashboard authentication issue (different user context)

**Fixes:**

1. **Verify Dashboard API URL:**
   ```bash
   # Check Dashboard's environment configuration
   # Look for NEXT_PUBLIC_API_URL or similar
   grep -r "API_URL\|GATEWAY" /path/to/dashboard/.env*
   ```

2. **Compare URLs:**
   - Dashboard's configured Gateway URL
   - CLI's `$GATEWAY_URL`
   - These must match exactly

3. **Check browser Network tab:**
   - Open Dashboard in browser
   - Open DevTools > Network
   - Look for API requests to Gateway
   - Verify request URL matches expected Gateway

4. **Check CORS headers:**
   - In Network tab, look for CORS preflight (OPTIONS) requests
   - Verify `Access-Control-Allow-Origin` includes Dashboard origin

5. **Verify same user context:**
   - CLI JWT and Dashboard session should be for same user
   - Different users may have different event visibility

---

### Event Shows But Detail Crashes

**Symptom:**
- Event appears in list view
- Clicking to open detail causes crash or error

**Likely Causes:**
1. Payload shape mismatch with Dashboard's expected schema
2. Missing required fields in event data
3. Invalid JSON in payload
4. Dashboard component not handling null/undefined

**Fixes:**

1. **Check event payload shape:**
   ```bash
   curl -sS "${GATEWAY_URL}/v1/events/list?limit=1&eventType=system.smoke_test" \
     -H "Authorization: Bearer $CLERK_JWT" | jq '.events[0].payload'
   ```

2. **Verify payload is valid JSON:**
   ```bash
   curl -sS "${GATEWAY_URL}/v1/events/list?limit=1" \
     -H "Authorization: Bearer $CLERK_JWT" \
     | jq '.events[0].payload | type'
   # Should return "object", not "string"
   ```

3. **Check for required fields:**
   - Review Dashboard's event detail component
   - Identify which fields it expects
   - Verify smoke test event has those fields

4. **Check browser console for specific error:**
   - Open DevTools > Console
   - Click on event to trigger error
   - Look for specific property access errors (e.g., "Cannot read property 'x' of undefined")

---

## Connection Issues

### Connection Refused

**Symptom:**
```
curl: (7) Failed to connect to localhost port 4000: Connection refused
```

**Fixes:**

1. **Verify Gateway is running:**
   ```bash
   # Check if process is running
   ps aux | grep gateway

   # Or if using Docker
   docker ps | grep gateway
   ```

2. **Check correct port:**
   ```bash
   # Verify GATEWAY_URL port matches Gateway's listening port
   echo $GATEWAY_URL

   # Check what's listening
   lsof -i :4000
   ```

3. **Start Gateway if not running:**
   ```bash
   # Method depends on your setup
   cd /path/to/gateway && npm start
   # or
   docker-compose up -d gateway
   ```

---

### Missing Environment Variables

**Symptom:**
```
-bash: GATEWAY_URL: Set GATEWAY_URL
```

**Fixes:**

1. **Set required environment variables:**
   ```bash
   export GATEWAY_URL="http://localhost:4000"
   export CLERK_JWT="eyJ..."
   ```

2. **Add to shell profile for persistence:**
   ```bash
   echo 'export GATEWAY_URL="http://localhost:4000"' >> ~/.bashrc
   source ~/.bashrc
   ```

3. **Use a .env file:**
   ```bash
   # Create .env in project root
   echo 'GATEWAY_URL=http://localhost:4000' > .env

   # Source before running
   source .env && ./smoke_dashboard_gateway.sh
   ```

---

## Missing Dependencies

### Missing curl/jq/python3

**Symptom:**
```
Missing curl
```
or
```
Missing jq
```

**Fixes:**

1. **macOS:**
   ```bash
   brew install curl jq python3
   ```

2. **Ubuntu/Debian:**
   ```bash
   sudo apt-get update && sudo apt-get install -y curl jq python3
   ```

3. **Alpine:**
   ```bash
   apk add curl jq python3
   ```

---

## Response Format Issues

### jq Parse Error

**Symptom:**
```
parse error: Invalid numeric literal at line 1, column 5
```

**Likely Causes:**
1. Gateway returned HTML instead of JSON (error page)
2. Gateway returned plain text
3. Empty response

**Fixes:**

1. **Check raw response:**
   ```bash
   curl -sS "${GATEWAY_URL}/health"
   # Look at actual output - is it JSON?
   ```

2. **Check for HTML error pages:**
   ```bash
   curl -sS "${GATEWAY_URL}/health" | head -1
   # If starts with <!DOCTYPE or <html, it's an error page
   ```

3. **Verify correct URL:**
   - Check for typos in GATEWAY_URL
   - Verify protocol (http vs https)
   - Verify path

---

## Quick Diagnostic Script

Run this to diagnose common issues:

```bash
#!/usr/bin/env bash
echo "=== Environment ==="
echo "GATEWAY_URL: ${GATEWAY_URL:-NOT SET}"
echo "CLERK_JWT: ${CLERK_JWT:+SET (${#CLERK_JWT} chars)}"
echo "CLERK_JWT: ${CLERK_JWT:-NOT SET}"

echo ""
echo "=== Dependencies ==="
for cmd in curl jq python3; do
    if command -v $cmd &>/dev/null; then
        echo "$cmd: OK ($(command -v $cmd))"
    else
        echo "$cmd: MISSING"
    fi
done

echo ""
echo "=== Gateway Connectivity ==="
if [[ -n "$GATEWAY_URL" ]]; then
    if curl -sS --connect-timeout 5 "${GATEWAY_URL}/health" &>/dev/null; then
        echo "Health endpoint: OK"
    else
        echo "Health endpoint: FAILED"
    fi
fi

echo ""
echo "=== JWT Check ==="
if [[ -n "$CLERK_JWT" ]]; then
    EXP=$(echo "$CLERK_JWT" | cut -d. -f2 | base64 -d 2>/dev/null | jq -r '.exp // empty' 2>/dev/null)
    if [[ -n "$EXP" ]]; then
        NOW=$(date +%s)
        if [[ "$EXP" -gt "$NOW" ]]; then
            echo "JWT expires: $(date -r $EXP) (valid)"
        else
            echo "JWT expires: $(date -r $EXP) (EXPIRED)"
        fi
    else
        echo "Could not parse JWT expiration"
    fi
fi
```
