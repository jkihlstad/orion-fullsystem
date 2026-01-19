# Calendar App Test Matrix

This directory contains comprehensive tests for the Orion Calendar integration.
These tests validate calendar event capture, bi-directional sync with Apple Calendar,
Motion-like auto-scheduling, and approval workflows.

## Test Overview

| Test ID | Category | Test Name | Script |
|---------|----------|-----------|--------|
| CAL-1 | Golden Flow | Silent Sign-In | `golden_flow.sh` |
| CAL-2 | Golden Flow | Local Calendar Permissions | `golden_flow.sh` |
| CAL-3 | Golden Flow | Import from Apple Calendar | `golden_flow.sh` |
| CAL-4 | Golden Flow | Create/Update Event + Bi-directional Sync | `golden_flow.sh` |
| CE-1 | Events | Session Started | `test_events.sh` |
| CE-2 | Events | Permission Granted/Denied | `test_events.sh` |
| CE-3 | Events | Sync Started/Completed | `test_events.sh` |
| CE-4 | Events | Event Imported | `test_events.sh` |
| CE-5 | Events | Event Created/Updated/Deleted | `test_events.sh` |
| CE-6 | Events | Event Locked/Unlocked | `test_events.sh` |
| CE-7 | Events | Reschedule Proposed/Approved/Applied | `test_events.sh` |
| CE-8 | Events | Event Change Blocked | `test_events.sh` |
| CS-1 | Scheduling | Create Flexible Events | `test_scheduling.sh` |
| CS-2 | Scheduling | Create Locked Events | `test_scheduling.sh` |
| CS-3 | Scheduling | Run Auto-Schedule | `test_scheduling.sh` |
| CS-4 | Scheduling | Verify Locked Events Don't Move | `test_scheduling.sh` |
| CS-5 | Scheduling | Verify Reason Fields | `test_scheduling.sh` |
| CA-1 | Approval | Create Shared Event | `test_approval_flow.sh` |
| CA-2 | Approval | Request Time Change | `test_approval_flow.sh` |
| CA-3 | Approval | Send Approval Request | `test_approval_flow.sh` |
| CA-4 | Approval | Verify Status Changes | `test_approval_flow.sh` |
| CA-5 | Approval | Event Updates After Approval | `test_approval_flow.sh` |
| CD-1 | Dashboard | Filter Calendar Events | `verify_dashboard.sh` |
| CD-2 | Dashboard | Verify Sync Runs | `verify_dashboard.sh` |
| CD-3 | Dashboard | Verify Event Import Details | `verify_dashboard.sh` |
| CD-4 | Dashboard | Brain Query Integration | `verify_dashboard.sh` |

---

## Golden Flow Tests (CAL-*)

### CAL-1: Silent Sign-In
**Purpose**: Verify that the calendar integration authenticates silently using existing Orion auth.

**Steps**:
1. Start with valid Clerk JWT session
2. Initialize calendar integration
3. Verify no additional authentication prompts
4. Confirm `calendar.session_started` event emitted

**Expected Result**: Calendar connects without user intervention.

### CAL-2: Local Calendar Permissions
**Purpose**: Verify proper handling of macOS/iOS calendar permissions.

**Steps**:
1. Request calendar access
2. Check for system permission prompt (first time only)
3. Verify permission status captured
4. Confirm `calendar.permission_granted` or `calendar.permission_denied` event

**Expected Result**: Permission status correctly captured and stored.

### CAL-3: Import from Apple Calendar
**Purpose**: Verify events are imported from Apple Calendar into Orion.

**Steps**:
1. Trigger initial sync
2. Read events from Apple Calendar API
3. Transform to Orion event format
4. Emit `calendar.event_imported` for each event
5. Verify sync completion with `calendar.sync_completed`

**Expected Result**: All Apple Calendar events visible in Orion with correct title/time.

### CAL-4: Create/Update Event + Bi-directional Sync
**Purpose**: Verify changes in Orion sync back to Apple Calendar.

**Steps**:
1. Create new event in Orion
2. Verify `calendar.event_created` emitted
3. Confirm event appears in Apple Calendar
4. Update event time in Orion
5. Verify `calendar.event_updated` emitted
6. Confirm change reflected in Apple Calendar

**Expected Result**: Full bi-directional sync between Orion and Apple Calendar.

---

## Calendar Event Types (14 Total)

### Complete Event List

| Event Type | Description | Key Fields |
|------------|-------------|------------|
| `calendar.session_started` | Calendar integration initialized | `sessionId`, `calendarProvider` |
| `calendar.permission_granted` | User granted calendar access | `permissionScope`, `calendarIds` |
| `calendar.permission_denied` | User denied calendar access | `denialReason` |
| `calendar.sync_started` | Calendar sync initiated | `syncId`, `syncType`, `calendarIds` |
| `calendar.sync_completed` | Calendar sync finished | `syncId`, `eventsImported`, `eventsUpdated`, `duration` |
| `calendar.event_imported` | Event imported from external calendar | `eventId`, `title`, `startTime`, `endTime`, `source` |
| `calendar.event_created` | New event created in Orion | `eventId`, `title`, `startTime`, `endTime`, `isLocked` |
| `calendar.event_updated` | Event modified | `eventId`, `changes`, `previousValues` |
| `calendar.event_deleted` | Event removed | `eventId`, `title`, `deletedAt` |
| `calendar.event_locked` | Event marked as immovable | `eventId`, `lockedBy`, `reason` |
| `calendar.event_unlocked` | Event marked as movable | `eventId`, `unlockedBy` |
| `calendar.event_reschedule_proposed` | Auto-scheduler suggested move | `eventId`, `proposedStart`, `proposedEnd`, `reason` |
| `calendar.event_reschedule_approved` | User/attendee approved move | `eventId`, `approvedBy`, `approvalMethod` |
| `calendar.event_reschedule_applied` | Rescheduled time applied | `eventId`, `newStart`, `newEnd`, `reason` |
| `calendar.event_change_blocked` | Change prevented (locked/conflict) | `eventId`, `attemptedChange`, `blockReason` |

### Event Payload Examples

#### calendar.session_started
```json
{
    "type": "calendar.session_started",
    "timestamp": "2024-01-15T09:00:00Z",
    "data": {
        "sessionId": "cal-session-12345",
        "calendarProvider": "apple",
        "connectedCalendars": ["personal", "work"],
        "syncEnabled": true
    }
}
```

#### calendar.event_imported
```json
{
    "type": "calendar.event_imported",
    "timestamp": "2024-01-15T09:00:15Z",
    "data": {
        "eventId": "evt-abc123",
        "externalId": "apple-cal-xyz789",
        "title": "Team Standup",
        "startTime": "2024-01-16T10:00:00Z",
        "endTime": "2024-01-16T10:30:00Z",
        "location": "Zoom",
        "attendees": ["alice@example.com", "bob@example.com"],
        "source": "apple_calendar",
        "calendarName": "Work"
    }
}
```

#### calendar.event_reschedule_proposed
```json
{
    "type": "calendar.event_reschedule_proposed",
    "timestamp": "2024-01-15T09:15:00Z",
    "data": {
        "eventId": "evt-def456",
        "title": "Project Review",
        "currentStart": "2024-01-16T14:00:00Z",
        "currentEnd": "2024-01-16T15:00:00Z",
        "proposedStart": "2024-01-16T11:00:00Z",
        "proposedEnd": "2024-01-16T12:00:00Z",
        "reason": "Conflict with locked meeting; moved to available morning slot",
        "affectedAttendees": ["carol@example.com"]
    }
}
```

#### calendar.event_locked
```json
{
    "type": "calendar.event_locked",
    "timestamp": "2024-01-15T09:20:00Z",
    "data": {
        "eventId": "evt-ghi789",
        "title": "Board Meeting",
        "lockedBy": "user-12345",
        "reason": "Critical meeting - cannot be moved"
    }
}
```

---

## Feature Tests

### Motion-like Auto-Scheduling

The calendar integration supports Motion-style intelligent scheduling:

1. **Flexible Events**: Can be automatically rescheduled to optimize calendar
2. **Locked Events**: Fixed in place, auto-scheduler works around them
3. **Priority Weights**: Higher priority events scheduled first
4. **Deadline Awareness**: Events with deadlines scheduled before deadline
5. **Buffer Time**: Configurable gaps between meetings

Test with `test_scheduling.sh`:
```bash
./test_scheduling.sh
```

### Approval Flow

When rescheduling affects shared events:

1. **Propose Change**: Auto-scheduler generates proposal
2. **Request Approval**: Notification sent to attendees (email/SMS)
3. **Track Status**: Monitor approval responses
4. **Apply or Reject**: Execute approved changes

Test with `test_approval_flow.sh`:
```bash
./test_approval_flow.sh
```

### Sync Toggle

Users can control sync behavior:
- Enable/disable sync per calendar
- Set sync frequency
- Configure conflict resolution rules

---

## Dashboard Verification Steps

### Filtering Calendar Events
1. Open Orion Dashboard
2. Navigate to Activity/Events section
3. Use filter: type = `calendar.*` or category = `calendar`
4. Verify events appear sorted by timestamp

### Required Verifications
- [ ] `calendar.event_imported` shows title and time
- [ ] Sync events show event counts
- [ ] Reschedule proposals show before/after times
- [ ] Locked status visible on events

### Example Brain Queries

Test these queries against the Brain after calendar sync:

```
"What meetings do I have tomorrow?"
Expected: List of calendar events for tomorrow with times and titles

"Which events were moved and why?"
Expected: List of rescheduled events with reason fields

"Show me my calendar for next week"
Expected: Summary of events grouped by day

"What meetings are locked?"
Expected: List of events marked as immovable

"When is my next meeting with [person]?"
Expected: Next event with that attendee
```

---

## Running Tests

### Prerequisites
1. Configure `tools/.env` with valid credentials
2. Ensure gateway is accessible
3. Grant calendar permissions on device (for real sync tests)

### Execute Tests

```bash
# Run golden flow test
./golden_flow.sh

# Test all event types
./test_events.sh

# Test auto-scheduling
./test_scheduling.sh

# Test approval workflow
./test_approval_flow.sh

# Verify dashboard (requires sync to run first)
./verify_dashboard.sh
```

### Test Sequence
For complete validation, run in order:
1. `golden_flow.sh` - Establish baseline, verify auth and sync
2. `test_events.sh` - Verify all 14 event types
3. `test_scheduling.sh` - Test Motion-like scheduling
4. `test_approval_flow.sh` - Test shared event approval
5. `verify_dashboard.sh` - Confirm dashboard visibility

---

## Troubleshooting

### Events Not Syncing
1. Check calendar permissions in System Settings
2. Verify calendar integration is enabled in Orion settings
3. Check for sync errors in logs
4. Confirm network connectivity

### Permission Issues
1. Reset calendar permissions: Settings > Privacy > Calendar
2. Re-authorize Orion calendar access
3. Check for system-level restrictions (MDM, etc.)

### Scheduling Not Working
1. Ensure events are not all locked
2. Check for sufficient free time slots
3. Verify scheduling preferences are configured
4. Review conflict resolution rules

### Approval Notifications Not Received
1. Verify contact information is correct
2. Check spam/junk folders for emails
3. Confirm SMS permissions if using text
4. Test notification service connectivity
