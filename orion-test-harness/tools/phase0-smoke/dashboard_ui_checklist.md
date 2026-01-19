# Dashboard UI Smoke Test Checklist

Manual verification steps to confirm the Dashboard correctly displays smoke test events.

## Prerequisites

- [ ] CLI smoke test has been run (`./smoke_dashboard_gateway.sh`)
- [ ] Dashboard is accessible at expected URL (e.g., `http://localhost:3000`)
- [ ] Valid Clerk session is available

---

## Step 1: Launch Dashboard

- [ ] Open Dashboard URL in browser
- [ ] **Expected**: Silent sign-in with Clerk (no login prompt if already authenticated)
- [ ] **Expected**: Dashboard home page loads without errors
- [ ] **Verify**: No console errors in browser DevTools

### Troubleshooting
- If login prompt appears: Check Clerk session/cookies
- If redirect loop: Verify Clerk configuration in Dashboard

---

## Step 2: Navigate to Events/Activity View

- [ ] Locate Events or Activity section in navigation
- [ ] Click to open Events/Activity page
- [ ] **Expected**: Page loads and shows event list or empty state
- [ ] **Verify**: No loading spinners stuck indefinitely

### Troubleshooting
- If page shows error: Check browser console for API errors
- If empty but CLI works: Verify Dashboard API URL matches Gateway

---

## Step 3: Filter by Today

- [ ] Locate date filter or time range selector
- [ ] Select "Today" or set date range to include current date
- [ ] **Expected**: Event list updates to show today's events
- [ ] **Verify**: Smoke test event should appear in list

### Troubleshooting
- If no events: Check timezone settings
- If filter not working: Verify filter API query parameters

---

## Step 4: Search for Smoke Test Event

- [ ] Use search box or filter options
- [ ] Search by one of:
  - Event type: `system.smoke_test`
  - Trace ID: `suite-smoke-YYYYMMDD` (today's date)
  - Event ID from `/tmp/orion_spine/smoke_eventId.txt`
- [ ] **Expected**: Smoke test event appears in results
- [ ] **Verify**: Event shows correct sourceApp: `dashboard`

### Troubleshooting
- If search returns nothing: Try broader search terms
- If event type not searchable: Check if eventType filter exists

---

## Step 5: Open Event Detail View

- [ ] Click on the smoke test event to open detail view
- [ ] **Expected**: Detail modal or page opens without errors
- [ ] **Verify**: The following fields are displayed correctly:

| Field | Expected Value |
|-------|----------------|
| eventId | UUID format |
| eventType | `system.smoke_test` |
| sourceApp | `dashboard` |
| timestampMs | Recent timestamp (today) |
| privacyScope | `private` |
| consentVersion | `current` |
| traceId | `suite-smoke-YYYYMMDD` |
| payload.note | `dashboard+gateway smoke` |

### Troubleshooting
- If detail crashes: Check payload shape compatibility
- If fields missing: Verify event schema in Dashboard

---

## Step 6: Verify Payload Display

- [ ] Locate payload section in event detail
- [ ] **Expected**: Payload displays as formatted JSON or key-value pairs
- [ ] **Verify**: `note` field shows `dashboard+gateway smoke`
- [ ] **Verify**: No "undefined" or "null" where data should appear

### Troubleshooting
- If payload shows raw string: Check JSON parsing in Dashboard
- If payload empty: Verify payload was included in ingested event

---

## Pass/Fail Summary

### Pass Criteria
- [ ] Dashboard loads with silent sign-in
- [ ] Events/Activity page shows event list
- [ ] Smoke test event is findable via filter/search
- [ ] Event detail view renders all fields correctly
- [ ] Payload displays with correct content

### Fail Criteria
- [ ] Any page fails to load or shows error
- [ ] Authentication issues prevent access
- [ ] Smoke test event not visible despite successful CLI test
- [ ] Event detail view crashes or shows malformed data
- [ ] Console errors during any step

---

## Notes

Record any issues or observations here:

```
Date:
Tester:
Dashboard URL:
Gateway URL:
Result: PASS / FAIL
Notes:
```
