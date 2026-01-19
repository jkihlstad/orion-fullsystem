# Phase 1: Calendar App Test Playbook - Window D Specification

This playbook validates the Calendar app integration for the Orion test harness following the Window D specification.

---

## D1: Pre-flight Checklist

Before running the calendar golden flow tests, complete ALL of the following:

- [ ] **Environment Configuration**
  - [ ] Configure `tools/.env` or `tools/env.sh` with valid credentials:
    - `GATEWAY_URL` - Orion gateway endpoint (required)
    - `CLERK_JWT` - Valid Clerk authentication token (required)
    - `ADMIN_API_KEY` - Admin API key for dashboard verification (optional)
  - [ ] Verify gateway is accessible: `curl -s $GATEWAY_URL/health`

- [ ] **Device/Simulator Setup**
  - [ ] iOS device or simulator is running and accessible
  - [ ] Orion app is installed and logged in with test account
  - [ ] Apple Calendar app has at least one test calendar configured

- [ ] **Calendar Permissions**
  - [ ] Navigate to iOS Settings > Privacy & Security > Calendars
  - [ ] Verify Orion is listed (if previously denied, toggle OFF then ON)
  - [ ] OR: Fresh install - permission prompt will appear on first access

- [ ] **Test Event Preparation**
  - [ ] Create at least one event in Apple Calendar for import testing
  - [ ] Note the event title and time for verification

- [ ] **Network & Sync**
  - [ ] Device has stable network connection
  - [ ] iCloud Calendar sync is not actively running
  - [ ] No conflicting background sync processes

---

## D2: Golden Flow Tests (CAL-1 through CAL-4)

The calendar golden flow validates four critical user journeys:

| Test ID | Test Name | Event(s) Emitted |
|---------|-----------|------------------|
| CAL-1 | Launch + Permissions | `session_started`, `permission_granted` |
| CAL-2 | Import from Apple Calendar | `sync_started`, `sync_completed`, `event_imported` |
| CAL-3 | Create Event in Orion | `event_created` |
| CAL-4 | Bi-directional Sync Toggle | `sync_setting_changed` |

### CAL-1: Launch + Permissions

**Purpose**: Verify app launch captures session and calendar permission grant.

**Steps**:
1. Launch Orion Calendar app
2. If prompted, grant calendar access permission
3. Verify events are emitted

**Expected Events**:
```json
{
    "type": "calendar.session_started",
    "data": {
        "sessionId": "<uuid>",
        "appVersion": "1.0.0",
        "platform": "ios"
    }
}
```

```json
{
    "type": "calendar.permission_granted",
    "data": {
        "permissionScope": "full_access",
        "calendarIds": ["personal", "work"],
        "grantedAt": "<timestamp>"
    }
}
```

### CAL-2: Import from Apple Calendar

**Purpose**: Verify sync lifecycle and event import from Apple Calendar.

**Steps**:
1. Ensure Apple Calendar has at least one event
2. Trigger sync in Orion (pull-to-refresh or Settings > Sync Now)
3. Wait for sync to complete
4. Verify imported events appear in Orion

**Expected Events**:
```json
{
    "type": "calendar.sync_started",
    "data": {
        "syncId": "<uuid>",
        "syncType": "full",
        "source": "apple_calendar"
    }
}
```

```json
{
    "type": "calendar.sync_completed",
    "data": {
        "syncId": "<uuid>",
        "eventsImported": 3,
        "eventsUpdated": 0,
        "duration": 1250,
        "status": "success"
    }
}
```

```json
{
    "type": "calendar.event_imported",
    "data": {
        "eventId": "<uuid>",
        "externalId": "apple-cal-123",
        "title": "Team Standup",
        "startTime": "2024-01-16T10:00:00Z",
        "endTime": "2024-01-16T10:30:00Z",
        "source": "apple_calendar"
    }
}
```

### CAL-3: Create Event in Orion

**Purpose**: Verify events created natively in Orion are captured.

**Steps**:
1. Tap "+" to create new event
2. Fill in event details:
   - Title: "Test Event from Orion"
   - Date: Tomorrow
   - Time: 2:00 PM - 3:00 PM
3. Save the event
4. Verify event appears in calendar

**Expected Event**:
```json
{
    "type": "calendar.event_created",
    "data": {
        "eventId": "<uuid>",
        "title": "Test Event from Orion",
        "startTime": "2024-01-17T14:00:00Z",
        "endTime": "2024-01-17T15:00:00Z",
        "isLocked": false,
        "calendarName": "Work"
    }
}
```

### CAL-4: Bi-directional Sync Toggle Test

**Purpose**: Verify sync setting changes are captured.

**Steps**:
1. Navigate to Settings > Sync Options
2. Toggle "Sync to Apple Calendar" to OFF
3. Verify setting change event
4. Toggle "Sync to Apple Calendar" to ON
5. Verify second setting change event

**Expected Events**:
```json
{
    "type": "calendar.sync_setting_changed",
    "data": {
        "setting": "bi_directional_sync",
        "enabled": false,
        "previousValue": true,
        "changedAt": "<timestamp>"
    }
}
```

```json
{
    "type": "calendar.sync_setting_changed",
    "data": {
        "setting": "bi_directional_sync",
        "enabled": true,
        "previousValue": false,
        "changedAt": "<timestamp>"
    }
}
```

---

## D3: Dashboard Verification Steps

After running the golden flow, verify events in the Orion Dashboard:

### Step 1: Access Dashboard
1. Open Orion Dashboard in browser
2. Navigate to Events > Event Explorer

### Step 2: Filter Calendar Events
1. In the filter panel, set:
   - **Category**: `calendar`
   - **Time Range**: Last 24 hours
2. Apply filters

### Step 3: Verify Event Types Present
Check that ALL of the following event types appear:

| Event Type | Min Count | Status |
|------------|-----------|--------|
| `calendar.session_started` | 1 | [ ] |
| `calendar.permission_granted` | 1 | [ ] |
| `calendar.sync_started` | 1 | [ ] |
| `calendar.sync_completed` | 1 | [ ] |
| `calendar.event_imported` | 1+ | [ ] |
| `calendar.event_created` | 1 | [ ] |
| `calendar.sync_setting_changed` | 2 | [ ] |

### Step 4: Verify Event Details
1. Click on a `calendar.event_imported` event
2. Verify the following fields:
   - `title` matches the Apple Calendar event
   - `startTime` and `endTime` are correct
   - `source` = "apple_calendar"
   - `externalId` is present

### Step 5: Verify Source App
1. For all calendar events, verify:
   - `sourceApp` = "calendar" (or event category = "calendar")
   - `traceId` matches the test run ID

---

## D4: Negative Tests (CAL-N1, CAL-N2)

### CAL-N1: Permission Denied Handling

**Purpose**: Verify app handles permission denial gracefully.

**Steps**:
1. Go to iOS Settings > Privacy & Security > Calendars
2. Toggle OFF permission for Orion
3. Launch Orion Calendar app
4. Verify UI shows "Calendar access required" or similar blocked state
5. Verify `permission_denied` event is emitted

**Expected Event**:
```json
{
    "type": "calendar.permission_denied",
    "data": {
        "reason": "user_denied",
        "canRetry": true,
        "showSettingsPrompt": true
    }
}
```

**Pass Criteria**:
- [ ] UI shows clear indication that calendar access is blocked
- [ ] UI provides path to Settings to re-enable
- [ ] No crash or unexpected behavior

### CAL-N2: Duplicate Import Protection

**Purpose**: Verify sync handles rapid duplicate requests gracefully.

**Steps**:
1. Trigger sync in Orion
2. Immediately trigger sync again (within 2 seconds)
3. Verify no duplicate events are created
4. Verify appropriate handling (queue, debounce, or skip)

**Expected Behavior**:
- Second sync should be queued or skipped
- No duplicate `event_imported` events for the same external ID
- `sync_started` may fire twice, but `event_imported` should be deduplicated

**Pass Criteria**:
- [ ] No duplicate imported events in Orion
- [ ] No duplicate events in Dashboard (check by externalId)
- [ ] App remains stable during rapid sync

---

## D5: "Done" Criteria

The Calendar App Phase 1 testing is complete when ALL of the following are satisfied:

### Golden Flow Completeness
- [ ] CAL-1: `session_started` and `permission_granted` events ingested
- [ ] CAL-2: `sync_started`, `sync_completed`, and `event_imported` events ingested
- [ ] CAL-3: `event_created` event ingested
- [ ] CAL-4: `sync_setting_changed` events ingested (both ON and OFF)

### Dashboard Verification
- [ ] All event types visible when filtering by `calendar.*`
- [ ] Event details (title, timestamps) match actual data
- [ ] `sourceApp` = "calendar" for all events
- [ ] TraceId links related events together

### Negative Tests
- [ ] CAL-N1: Permission denied shows blocked UI, emits correct event
- [ ] CAL-N2: Duplicate sync does not create duplicate events

### Event Counts (Minimum)
| Event Type | Minimum Count |
|------------|---------------|
| `calendar.session_started` | 1 |
| `calendar.permission_granted` | 1 |
| `calendar.sync_started` | 1 |
| `calendar.sync_completed` | 1 |
| `calendar.event_imported` | 1 |
| `calendar.event_created` | 1 |
| `calendar.sync_setting_changed` | 2 |

**Total Minimum Events**: 8

### Sign-off
- [ ] All automated tests pass (`golden_flow.sh` exits 0)
- [ ] Dashboard verification complete (`verify_in_dashboard.sh` exits 0)
- [ ] Negative tests documented and passed
- [ ] Test run traceId recorded: `calendar-test-YYYYMMDD-<short>`

---

## Running Tests

### Execute Golden Flow
```bash
./golden_flow.sh
```

### Test Permissions
```bash
./test_permissions.sh
```

### Test Import Flow
```bash
./test_import.sh
```

### Test Bi-directional Sync
```bash
./test_bidirectional.sh
```

### Run Negative Tests
```bash
./test_negative.sh
```

### Verify in Dashboard
```bash
./verify_in_dashboard.sh
```

---

## Files in This Directory

| File | Description |
|------|-------------|
| `README.md` | This documentation (Window D specification) |
| `golden_flow.sh` | Main test script - CAL-1 through CAL-4 |
| `test_permissions.sh` | Permission grant/deny tests |
| `test_import.sh` | Apple Calendar import tests |
| `test_bidirectional.sh` | Bi-directional sync toggle tests |
| `test_negative.sh` | Negative tests CAL-N1, CAL-N2 |
| `verify_in_dashboard.sh` | Dashboard verification script |

---

## Troubleshooting

### Events Not Ingesting
1. Verify `CLERK_JWT` is valid and not expired
2. Check gateway connectivity: `curl $GATEWAY_URL/health`
3. Review gateway logs for errors
4. Ensure traceId format is correct

### Permission Events Missing
1. Revoke and re-grant calendar permission
2. Check iOS Settings > Privacy & Security > Calendars
3. Try fresh app install for clean permission state

### Sync Events Missing
1. Verify Apple Calendar has events to sync
2. Check network connectivity
3. Ensure iCloud is not actively syncing
4. Try manual sync trigger in app

### Dashboard Shows No Events
1. Verify filter is set to `calendar` category
2. Expand time range to "Last 7 days"
3. Check if ADMIN_API_KEY is configured for full access
4. Verify events were ingested (check test script output)
