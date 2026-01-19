# Browser App Test Matrix

This directory contains comprehensive tests for the Orion Browser extension/app.
These tests validate browser event capture, session management, and dashboard visibility.

## Test Overview

| Test ID | Category | Test Name | Script |
|---------|----------|-----------|--------|
| BF-1 | Golden Flow | Auth + Session Persistence | `golden_flow.sh` |
| BF-2 | Golden Flow | Basic Event Ingestion | `golden_flow.sh` |
| BE-1 | Events | Session Started | `test_events.sh` |
| BE-2 | Events | Page Visited | `test_events.sh` |
| BE-3 | Events | Scroll Tracking | `test_events.sh` |
| BE-4 | Events | Click Capture | `test_events.sh` |
| BE-5 | Events | Tab Management | `test_events.sh` |
| BE-6 | Events | Sensitive Input Detection | `test_events.sh` |
| BE-7 | Events | Snapshot Upload | `test_events.sh` |
| BD-1 | Dashboard | Event Filtering | `verify_dashboard.sh` |
| BD-2 | Dashboard | Event Detail Verification | `verify_dashboard.sh` |
| BD-3 | Dashboard | Brain Query Integration | `verify_dashboard.sh` |
| BB-1 | Break Tests | Offline Buffering | `break_tests.sh` |
| BB-2 | Break Tests | Mid-Session Kill | `break_tests.sh` |
| BB-3 | Break Tests | Private Mode | `break_tests.sh` |

---

## Golden Flow Tests (BF-*)

### BF-1: Auth + Session Persistence
**Purpose**: Verify that browser extension authenticates and maintains session state.

**Steps**:
1. Start browser extension with valid Clerk JWT
2. Verify session is established
3. Reload extension
4. Confirm session persists without re-authentication

**Expected Result**: Session remains active across extension reloads.

### BF-2: Basic Event Ingestion
**Purpose**: Verify that basic browser events are captured and ingested.

**Steps**:
1. Navigate to a test URL
2. Wait for event capture
3. Query admin endpoint for event
4. Verify `browser.page_visited` event exists

**Expected Result**: Event appears in admin delivery status within 5 seconds.

---

## Browser Event Types

### Complete Event List

| Event Type | Description | Key Fields |
|------------|-------------|------------|
| `browser.session_started` | Extension activated | `sessionId`, `browserInfo` |
| `browser.page_visited` | Page navigation | `url`, `title`, `referrer`, `visitTime`, `visitDuration` |
| `browser.scroll` | Scroll activity | `scrollPercent`, `scrollPosition`, `pageHeight` |
| `browser.click` | Click interaction | `elementType`, `targetText`, `coordinates` |
| `browser.tab_created` | New tab opened | `tabId`, `url`, `openerTabId` |
| `browser.tab_closed` | Tab closed | `tabId`, `closedUrl` |
| `browser.sensitive_input_detected` | Password/sensitive field | `inputType`, `fieldName` (no value captured) |
| `browser.snapshot_uploaded` | Screenshot/DOM snapshot | `snapshotId`, `blobUrl`, `pageUrl` |

### Event Payload Examples

#### browser.page_visited
```json
{
    "type": "browser.page_visited",
    "timestamp": "2024-01-15T10:30:00Z",
    "data": {
        "url": "https://example.com/page",
        "title": "Example Page",
        "referrer": "https://google.com/search?q=example",
        "visitTime": "2024-01-15T10:30:00Z",
        "visitDuration": 45,
        "browserName": "Chrome",
        "deviceType": "desktop"
    }
}
```

#### browser.scroll
```json
{
    "type": "browser.scroll",
    "timestamp": "2024-01-15T10:30:15Z",
    "data": {
        "url": "https://example.com/page",
        "scrollPercent": 75,
        "scrollPosition": 2400,
        "pageHeight": 3200,
        "viewportHeight": 800
    }
}
```

#### browser.click
```json
{
    "type": "browser.click",
    "timestamp": "2024-01-15T10:30:20Z",
    "data": {
        "url": "https://example.com/page",
        "elementType": "button",
        "targetText": "Submit",
        "elementId": "submit-btn",
        "coordinates": {"x": 450, "y": 320}
    }
}
```

---

## Dashboard Verification Steps

### Filtering Browser Events
1. Open Orion Dashboard
2. Navigate to Activity/Events section
3. Use filter: type = `browser.*` or category = `browsing`
4. Verify events appear sorted by timestamp

### Required Verifications
- [ ] `browser.page_visited` shows URL and title
- [ ] Event timestamps are accurate (within 5 seconds of actual time)
- [ ] Session grouping works correctly
- [ ] Click events show element context

### Example Brain Queries
Test these queries against the Brain after browser activity:

```
"What websites did I visit today?"
"How much time did I spend on news sites this week?"
"Show me my browsing history from yesterday"
"What was I researching about [topic]?"
```

---

## Running Tests

### Prerequisites
1. Configure `tools/.env` with valid credentials
2. Ensure gateway is accessible
3. Have browser extension installed (for manual steps)

### Execute Tests

```bash
# Run golden flow test
./golden_flow.sh

# Test all event types
./test_events.sh

# Verify dashboard (requires manual browser use first)
./verify_dashboard.sh

# Run break/edge case tests
./break_tests.sh
```

### Test Sequence
For complete validation, run in order:
1. `golden_flow.sh` - Establish baseline
2. (Manual) Use browser extension normally for 5 minutes
3. `test_events.sh` - Verify event types
4. `verify_dashboard.sh` - Check dashboard visibility
5. `break_tests.sh` - Test edge cases

---

## Troubleshooting

### Events Not Appearing
1. Check extension is authenticated (look for green status icon)
2. Verify network connectivity to gateway
3. Check browser console for extension errors
4. Confirm CLERK_JWT is valid and not expired

### Session Issues
1. Clear extension storage
2. Re-authenticate via Clerk
3. Check for multiple extension instances

### Dashboard Lag
- Events may take 5-30 seconds to appear in dashboard
- Check admin delivery endpoint for processing status
