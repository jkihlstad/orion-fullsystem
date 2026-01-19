# Browser Extension Test Playbook (Window B)

This playbook covers manual and automated testing for the Orion Browser Extension.

---

## Pre-Flight Checklist

Before running any tests, verify:

- [ ] **Extension Installed**: Browser extension is loaded (Chrome/Safari)
- [ ] **Extension Signed In**: User is authenticated via Clerk
- [ ] **Gateway Running**: `curl $GATEWAY_URL/health` returns OK
- [ ] **Dashboard Access**: Can log into Orion Dashboard
- [ ] **Environment Variables Set**:
  ```bash
  echo "GATEWAY_URL: $GATEWAY_URL"
  echo "CLERK_JWT set: $([ -n "$CLERK_JWT" ] && echo 'yes' || echo 'NO')"
  ```
- [ ] **Admin Endpoint Available**: For event verification

---

## Golden Flow Tests

### BR-1: Session Started

**Purpose**: Verify browser extension emits session_started on launch.

**Manual Test**:
1. Quit and relaunch browser
2. Check Dashboard for `browser.session_started` event
3. Verify timestamp is recent (within 1 minute)

**Expected Payload**:
```json
{
  "eventType": "browser.session_started",
  "timestamp": "<ISO8601>",
  "payload": {
    "browserName": "Chrome|Safari",
    "browserVersion": "...",
    "extensionVersion": "..."
  }
}
```

### BR-2: Page Visited

**Purpose**: Verify page visits are captured with URL and title.

**Manual Test**:
1. Visit `https://example.com`
2. Visit `https://wikipedia.org`
3. Visit `https://apple.com`
4. Check Dashboard for 3x `browser.page_visited` events

**Expected Payload**:
```json
{
  "eventType": "browser.page_visited",
  "timestamp": "<ISO8601>",
  "payload": {
    "url": "https://example.com/",
    "title": "Example Domain",
    "domain": "example.com",
    "referrer": "...",
    "tabId": "..."
  }
}
```

### BR-3: Scroll and Click

**Purpose**: Verify user interactions are captured.

**Manual Test**:
1. On a page, scroll down significantly
2. Click on a link or button
3. Check Dashboard for `browser.scroll` and `browser.click` events

**Expected Payloads**:
```json
{
  "eventType": "browser.scroll",
  "payload": {
    "url": "...",
    "scrollDepthPercent": 75,
    "direction": "down"
  }
}
```

```json
{
  "eventType": "browser.click",
  "payload": {
    "url": "...",
    "elementType": "link|button",
    "elementText": "...",
    "targetUrl": "..."
  }
}
```

---

## Dashboard Verification Steps

1. **Log into Orion Dashboard**
2. **Navigate to Events view**
3. **Filter by eventType**: `startsWith "browser."`
4. **Verify Event Count**:
   - At least 1x `browser.session_started`
   - At least 3x `browser.page_visited` (from BR-2)
   - At least 1x `browser.scroll` (from BR-3)
   - At least 1x `browser.click` (from BR-3)
5. **Inspect Individual Events**:
   - Click on each event
   - Verify `timestamp` is correct
   - Verify `sourceApp` = "browser-extension" or similar
   - Verify `payload` contains expected fields

---

## Feature-by-Feature Tests

| Feature | Test Script | Description |
|---------|-------------|-------------|
| Golden Flow | `golden_flow.sh` | Full BR-1, BR-2, BR-3 sequence |
| Navigation | `test_navigation.sh` | Back/forward button handling |
| Tab Management | `test_tabs.sh` | Tab create/switch/close |
| Sensitive Input | `test_sensitive_input.sh` | Password field safety |
| Offline Buffer | `test_offline_buffer.sh` | Event queuing when offline |

---

## Offline Buffer Test

### Purpose
Verify events are queued when offline and uploaded when connection restores.

### Manual Steps
1. **Enable Airplane Mode** on device (or disable network)
2. **Visit 3-5 URLs** in the browser
3. **Check Extension Storage** (if debugging): Should show queued events
4. **Re-enable Network**
5. **Wait 10-30 seconds** for upload
6. **Check Dashboard**: All queued events should appear

### Expected Behavior
- Events have timestamps from when they occurred (offline)
- Events appear in Dashboard after reconnect
- No duplicate events

---

## Triage Guide

### Symptom: No events appearing in Dashboard

1. **Check Extension Status**:
   - Is extension enabled?
   - Is user signed in?
   - Check extension popup for error messages

2. **Check Network**:
   ```bash
   curl -X POST "$GATEWAY_URL/v1/events/ingest" \
     -H "Authorization: Bearer $CLERK_JWT" \
     -H "Content-Type: application/json" \
     -d '{"eventType":"test.ping","timestamp":"2024-01-01T00:00:00Z","payload":{}}'
   ```
   Should return 200/201.

3. **Check Console Logs**:
   - Open browser DevTools
   - Go to extension's background page
   - Look for errors in Console

4. **Check Event Type Registration**:
   - Verify `browser.*` event types are registered in system

### Symptom: Events appear delayed

1. **Check batch settings**: Extension may batch events
2. **Check offline queue**: May be processing queued events
3. **Normal latency**: 1-5 seconds is acceptable

### Symptom: Missing specific event types

1. **Check event type**: Is it implemented in extension?
2. **Check permissions**: Does extension have required permissions?
3. **Check page context**: Some events only fire on certain pages

### Symptom: Duplicate events

1. **Check retry logic**: May be retrying failed uploads
2. **Check event deduplication**: Gateway should dedupe
3. **Check browser behavior**: Page reload may re-emit events

---

## "Done" Criteria

The Browser Extension passes Phase 1 testing when:

### Must Pass (P0)
- [ ] BR-1: `browser.session_started` appears on extension launch
- [ ] BR-2: `browser.page_visited` appears for each URL visited
- [ ] BR-3: `browser.scroll` and `browser.click` appear on user interaction
- [ ] All events have valid `timestamp` (ISO8601)
- [ ] All events have correct `sourceApp` identifier
- [ ] Events appear in Dashboard within 30 seconds

### Should Pass (P1)
- [ ] Navigation events (back/forward) work correctly
- [ ] Tab events work correctly (if implemented)
- [ ] Sensitive input detection works (no raw passwords)
- [ ] Offline buffer works (events queued and uploaded)

### Nice to Have (P2)
- [ ] Event batching for performance
- [ ] Proper error handling and retry
- [ ] Extension popup shows connection status

---

## Running Automated Tests

```bash
# Run full golden flow
./golden_flow.sh

# Verify in dashboard
./verify_in_dashboard.sh

# Run individual feature tests
./test_navigation.sh
./test_tabs.sh
./test_sensitive_input.sh
./test_offline_buffer.sh

# Triage issues
./triage.sh
```

---

## Environment Setup

```bash
# Required environment variables
export GATEWAY_URL="http://localhost:3001"  # or production URL
export CLERK_JWT="<your-jwt-token>"
export ADMIN_URL="http://localhost:3001/admin"  # if available

# Optional
export DEBUG=true  # Enable verbose output
```

---

## Notes

- Browser extension testing often requires manual interaction
- Automated scripts simulate the API calls but not actual browser behavior
- Always verify in real browser for final acceptance
- Test in both Chrome and Safari if supporting both
