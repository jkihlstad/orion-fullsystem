# Window E: Tasks App Test Playbook

This playbook validates the Tasks app integration for the Orion test harness.
Comprehensive testing of task management, lists, subtasks, attachments, calendar sync, and reliability.

---

## E1: Pre-flight Checklist

Before running the Tasks app tests, complete the following:

- [ ] Configure `tools/.env` with valid credentials:
  - `GATEWAY_URL` - Orion gateway endpoint
  - `CLERK_JWT` - Valid authentication token
  - `ADMIN_API_KEY` - Admin API key (for verification)
- [ ] Verify gateway is accessible: `curl -s $GATEWAY_URL/health`
- [ ] Ensure Tasks app integration is enabled for test user
- [ ] Confirm no conflicting task operations are in progress
- [ ] Verify calendar sync permissions (for E4 tests)
- [ ] Clear any previous test data if needed

---

## E2: Golden Flow Tests (TASK-1 through TASK-4)

The golden flow validates the core task lifecycle with proper event emission.

| Test ID | Test Name | Event(s) Emitted |
|---------|-----------|------------------|
| TASK-1 | Launch + Session | `tasks.session_started` |
| TASK-2 | Create Task | `tasks.task_created` |
| TASK-3 | Update Task | `tasks.task_updated` |
| TASK-4 | Complete Task | `tasks.task_completed` |

### TASK-1: Launch + Session

**Purpose**: Verify app launch initializes a session correctly.

**Steps**:
1. Launch Tasks app
2. Initialize session
3. Emit `tasks.session_started` event

**Expected Event**:
```json
{
    "type": "tasks.session_started",
    "traceId": "tasks-test-YYYYMMDD-<short>",
    "data": {
        "sessionId": "session-<uuid>",
        "deviceId": "device-<id>",
        "platform": "ios|android|macos|web",
        "appVersion": "1.0.0"
    }
}
```

### TASK-2: Create Task

**Purpose**: Verify task creation with title, due date, and priority.

**Steps**:
1. Create new task
2. Set title: "Test Task - Window E"
3. Set due date: 3 days from now
4. Set priority: high
5. Emit `tasks.task_created` event

**Expected Event**:
```json
{
    "type": "tasks.task_created",
    "traceId": "tasks-test-YYYYMMDD-<short>",
    "data": {
        "taskId": "task-<uuid>",
        "title": "Test Task - Window E",
        "dueDate": "2024-01-20T17:00:00Z",
        "priority": "high",
        "createdAt": "2024-01-17T10:00:00Z"
    }
}
```

### TASK-3: Update Task

**Purpose**: Verify task update - change title and add note.

**Steps**:
1. Select existing task
2. Change title to "Updated Test Task - Window E"
3. Add note: "This is a test note added during update"
4. Emit `tasks.task_updated` event

**Expected Event**:
```json
{
    "type": "tasks.task_updated",
    "traceId": "tasks-test-YYYYMMDD-<short>",
    "data": {
        "taskId": "task-<uuid>",
        "changes": {
            "title": "Updated Test Task - Window E",
            "note": "This is a test note added during update"
        },
        "updatedAt": "2024-01-17T11:00:00Z"
    }
}
```

### TASK-4: Complete Task

**Purpose**: Verify task completion is captured.

**Steps**:
1. Mark task as complete
2. Emit `tasks.task_completed` event

**Expected Event**:
```json
{
    "type": "tasks.task_completed",
    "traceId": "tasks-test-YYYYMMDD-<short>",
    "data": {
        "taskId": "task-<uuid>",
        "completedAt": "2024-01-17T12:00:00Z",
        "completedBy": "user-<id>"
    }
}
```

---

## E3: Feature Tests

### Lists/Folders Tests

Test task organization into lists and folders.

| Test ID | Description | Expected Event |
|---------|-------------|----------------|
| LIST-1 | Create list "Work" | `tasks.list_created` |
| LIST-2 | Create task in list | `tasks.task_created` with listId |

**Script**: `./test_lists.sh`

**LIST-1 Expected Event**:
```json
{
    "type": "tasks.list_created",
    "data": {
        "listId": "list-<uuid>",
        "name": "Work",
        "color": "#4A90D9"
    }
}
```

**LIST-2 Expected Event**:
```json
{
    "type": "tasks.task_created",
    "data": {
        "taskId": "task-<uuid>",
        "title": "Work Task",
        "listId": "list-<uuid>"
    }
}
```

### Subtask Tests

Test subtask creation and completion behavior.

| Test ID | Description | Expected Event |
|---------|-------------|----------------|
| SUB-1 | Create parent task | `tasks.task_created` |
| SUB-2 | Add subtask 1 | `tasks.subtask_created` |
| SUB-3 | Add subtask 2 | `tasks.subtask_created` |
| SUB-4 | Complete subtask 1 | `tasks.subtask_completed` |
| SUB-5 | Verify parent NOT auto-completed | No `tasks.task_completed` |

**Script**: `./test_subtasks.sh`

**Subtask Created Event**:
```json
{
    "type": "tasks.subtask_created",
    "data": {
        "subtaskId": "subtask-<uuid>",
        "parentTaskId": "task-<uuid>",
        "title": "Subtask 1",
        "position": 0
    }
}
```

**Subtask Completed Event**:
```json
{
    "type": "tasks.subtask_completed",
    "data": {
        "subtaskId": "subtask-<uuid>",
        "parentTaskId": "task-<uuid>",
        "completedAt": "2024-01-17T12:00:00Z"
    }
}
```

### Attachment Tests

Test file attachments using blob upload.

| Test ID | Description | Verification |
|---------|-------------|--------------|
| ATT-1 | Request upload URL | Uses `/v1/blobs/signUpload` |
| ATT-2 | Upload file | Direct upload to signed URL |
| ATT-3 | Attach to task | `tasks.attachment_uploaded` with blobRef |

**Script**: `./test_attachments.sh`

**Important**: Attachments must use blob references, NOT base64 encoding.

**Expected Event**:
```json
{
    "type": "tasks.attachment_uploaded",
    "data": {
        "attachmentId": "att-<uuid>",
        "taskId": "task-<uuid>",
        "blobRef": "blob-<hash>",
        "filename": "test-image.png",
        "mimeType": "image/png",
        "size": 12345
    }
}
```

---

## E4: Calendar Sync Tests (TASK-CAL-1 through TASK-CAL-3)

Test calendar synchronization feature.

| Test ID | Test Name | Expected Result |
|---------|-----------|-----------------|
| TASK-CAL-1 | Enable Sync | `tasks.calendar_sync_enabled` |
| TASK-CAL-2 | Create Synced Task | Calendar event created |
| TASK-CAL-3 | Disable Sync + Create | NO calendar event |

**Script**: `./test_calendar_sync.sh`

### TASK-CAL-1: Enable Calendar Sync

**Steps**:
1. Navigate to Settings > Calendar Sync
2. Enable calendar synchronization
3. Select target calendar

**Expected Event**:
```json
{
    "type": "tasks.calendar_sync_enabled",
    "data": {
        "calendarId": "cal-<id>",
        "syncDirection": "both",
        "enabledAt": "2024-01-17T10:00:00Z"
    }
}
```

### TASK-CAL-2: Create Synced Task

**Steps**:
1. Create task with due date while sync is enabled
2. Verify calendar event is created

**Expected Events**:
```json
{
    "type": "tasks.task_created",
    "data": {
        "taskId": "task-<uuid>",
        "title": "Synced Task",
        "dueDate": "2024-01-20T17:00:00Z",
        "calendarEventId": "event-<uuid>"
    }
}
```

**Verification**: Query calendar API to confirm event exists.

### TASK-CAL-3: Disable Sync + Create Task

**Steps**:
1. Disable calendar synchronization
2. Create task with due date
3. Verify NO calendar event is created

**Expected Event**:
```json
{
    "type": "tasks.calendar_sync_disabled",
    "data": {
        "calendarId": "cal-<id>",
        "disabledAt": "2024-01-17T11:00:00Z"
    }
}
```

**Verification**: Task event should NOT contain `calendarEventId`.

---

## E5: Dashboard Verification

Verify all events appear correctly in the Orion dashboard.

**Script**: `./verify_in_dashboard.sh`

### Verification Checklist

| Event Type | Min Count | Required Fields |
|------------|-----------|-----------------|
| `tasks.session_started` | 1 | `sessionId`, `deviceId` |
| `tasks.task_created` | 1 | `taskId`, `title`, `dueDate`, `priority` |
| `tasks.task_updated` | 1 | `taskId`, `changes` |
| `tasks.task_completed` | 1 | `taskId`, `completedAt` |
| `tasks.list_created` | 1 | `listId`, `name` |
| `tasks.subtask_created` | 2 | `subtaskId`, `parentTaskId` |
| `tasks.subtask_completed` | 1 | `subtaskId`, `completedAt` |
| `tasks.attachment_uploaded` | 1 | `attachmentId`, `blobRef` |
| `tasks.calendar_sync_enabled` | 1 | `calendarId` |

### TraceId Verification

All events in a test run should share the same `traceId` format:
```
tasks-test-YYYYMMDD-<short>
```

Example: `tasks-test-20240117-a1b2`

---

## E6: Negative/Reliability Tests

Test error handling and offline behavior.

**Script**: `./test_offline.sh`

### Airplane Mode Test

| Step | Action | Verification |
|------|--------|--------------|
| 1 | Enable airplane mode | Network disconnected |
| 2 | Create task | Task saved locally |
| 3 | Complete task | Completion saved locally |
| 4 | Disable airplane mode | Network restored |
| 5 | Wait for sync | Events uploaded to server |

**Expected Behavior**:
- Events should be queued locally during offline
- Events should upload automatically when connection restored
- Event timestamps should reflect original action time, not upload time

### Duplicate Protection Test

| Step | Action | Verification |
|------|--------|--------------|
| 1 | Create task | Task created |
| 2 | Rapidly tap complete twice | Only ONE completion event |

**Expected Behavior**:
- Server should deduplicate based on event ID
- Only one `tasks.task_completed` event should exist
- UI should prevent double-tap completion

### Error Scenarios

| Scenario | Expected Behavior |
|----------|-------------------|
| Invalid task ID on complete | Error response, no event |
| Missing required fields | Validation error |
| Expired JWT | 401, retry with refresh |
| Rate limit exceeded | 429, exponential backoff |

---

## E7: "Done" Criteria

The Tasks app Window E test suite passes when ALL of the following are met:

### Golden Flow (E2)
- [ ] TASK-1: `session_started` event ingested successfully
- [ ] TASK-2: `task_created` event with title, dueDate, priority
- [ ] TASK-3: `task_updated` event with changes object
- [ ] TASK-4: `task_completed` event with completedAt

### Feature Tests (E3)
- [ ] Lists: `list_created` and task with `listId` reference
- [ ] Subtasks: `subtask_created` (x2) and `subtask_completed`
- [ ] Subtasks: Completing subtask does NOT auto-complete parent
- [ ] Attachments: Uses `/v1/blobs/signUpload` (no base64)
- [ ] Attachments: `attachment_uploaded` with `blobRef`

### Calendar Sync (E4)
- [ ] TASK-CAL-1: `calendar_sync_enabled` event
- [ ] TASK-CAL-2: Task with `calendarEventId`, calendar event exists
- [ ] TASK-CAL-3: Task WITHOUT `calendarEventId` when sync disabled

### Dashboard (E5)
- [ ] All events visible in dashboard
- [ ] TraceId consistent across test run
- [ ] All required fields present

### Reliability (E6)
- [ ] Offline: Events queue and sync on reconnect
- [ ] Duplicate: Only one completion on rapid double-tap

### Summary

| Section | Tests | Status |
|---------|-------|--------|
| E1 Pre-flight | Checklist | [ ] |
| E2 Golden Flow | TASK-1 to TASK-4 | [ ] |
| E3 Features | Lists, Subtasks, Attachments | [ ] |
| E4 Calendar | TASK-CAL-1 to TASK-CAL-3 | [ ] |
| E5 Dashboard | Verification | [ ] |
| E6 Reliability | Offline, Duplicates | [ ] |

**Total Events Expected**: 12+ (depending on test variations)

---

## Running Tests

### Execute Golden Flow
```bash
./golden_flow.sh
```

### Execute Feature Tests
```bash
./test_lists.sh
./test_subtasks.sh
./test_attachments.sh
```

### Execute Calendar Sync Tests
```bash
./test_calendar_sync.sh
```

### Execute Reliability Tests
```bash
./test_offline.sh
```

### Verify in Dashboard
```bash
./verify_in_dashboard.sh
```

### Run All Tests
```bash
./golden_flow.sh && ./test_lists.sh && ./test_subtasks.sh && ./test_attachments.sh && ./test_calendar_sync.sh && ./verify_in_dashboard.sh
```

---

## Files in This Directory

| File | Description |
|------|-------------|
| `README.md` | This documentation (Window E specification) |
| `golden_flow.sh` | TASK-1 to TASK-4: Core task lifecycle |
| `test_lists.sh` | List/folder creation and task assignment |
| `test_subtasks.sh` | Subtask creation and completion |
| `test_attachments.sh` | File attachment with blob upload |
| `test_calendar_sync.sh` | TASK-CAL-1 to TASK-CAL-3: Calendar sync |
| `test_offline.sh` | Offline and reliability tests |
| `verify_in_dashboard.sh` | Dashboard verification |

---

## Troubleshooting

### Events Not Ingesting
1. Verify `CLERK_JWT` is valid and not expired
2. Check gateway connectivity: `curl -s $GATEWAY_URL/health`
3. Review gateway logs for errors
4. Verify event format matches schema

### Task Creation Fails
1. Ensure all required fields are provided
2. Check dueDate is in valid ISO format
3. Verify priority is one of: low, medium, high

### Calendar Sync Issues
1. Verify calendar permissions are granted
2. Check calendar API connectivity
3. Ensure calendarId is valid

### Attachment Upload Fails
1. Verify `/v1/blobs/signUpload` returns signed URL
2. Check file size limits
3. Ensure correct Content-Type header

### Offline Sync Issues
1. Verify local storage is not full
2. Check for event queue corruption
3. Ensure background sync is enabled
