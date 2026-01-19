# Tasks App Test Matrix

This directory contains the complete test suite for the Tasks app within the Orion ecosystem.

## Overview

The Tasks app provides task management with lists, subtasks, notes, attachments, AI prioritization, and calendar integration. All tests verify proper event emission for dashboard/brain consumption.

---

## Golden Flow (End-to-End)

The golden flow validates the critical user journey through task creation and completion.

| Test ID | Test Name | Description | Expected Result |
|---------|-----------|-------------|-----------------|
| TASK-1 | Silent Sign-In | Authenticate user without prompts | Session established, `tasks.session_started` emitted |
| TASK-2 | Create Task | Create task with due date, priority, tag | Task persisted, `tasks.task_created` emitted with metadata |
| TASK-3 | Complete Task | Mark task as complete, verify persistence | Task marked complete, `tasks.task_completed` emitted |
| TASK-4 | Calendar Sync | Toggle calendar sync on/off | Sync state changed, `tasks.calendar_sync_enabled/disabled` emitted |

### Running Golden Flow

```bash
./golden_flow.sh
```

---

## Feature Tests

### Lists and Smart Filters

Tests list management and intelligent filtering capabilities.

| Feature | Test Script | Description |
|---------|-------------|-------------|
| Create Lists | `test_lists.sh` | Create Work, Personal, and custom lists |
| List Assignment | `test_lists.sh` | Assign tasks to specific lists |
| Today Filter | `test_lists.sh` | Filter tasks due today |
| Scheduled Filter | `test_lists.sh` | Filter tasks with future due dates |
| Flagged Filter | `test_lists.sh` | Filter high-priority/flagged tasks |
| Count Verification | `test_lists.sh` | Verify filter counts match actual tasks |
| Metadata Persistence | `test_lists.sh` | Verify list metadata survives restart |

### Subtasks, Notes, and Attachments

Tests hierarchical task structure and rich content.

| Feature | Test Script | Description |
|---------|-------------|-------------|
| Subtask Creation | `test_subtasks.sh` | Create subtasks under parent task |
| Subtask Completion | `test_subtasks.sh` | Complete subtasks independently |
| Notes | `test_subtasks.sh` | Add and edit task notes |
| Image Attachments | `test_subtasks.sh` | Upload and attach images |
| BlobRef Storage | `test_subtasks.sh` | Verify blob reference storage |
| Completion Tracking | `test_subtasks.sh` | Track subtask completion percentage |

### Focus/DND Notifications

| Feature | Description |
|---------|-------------|
| Focus Mode Respect | Tasks respects system Focus mode |
| DND Integration | Notifications suppressed during DND |
| Priority Override | High-priority tasks can break through DND |

### AI Prioritization

Tests intelligent task ordering and recommendations.

| Feature | Test Script | Description |
|---------|-------------|-------------|
| Deadline Analysis | `test_ai_priority.sh` | AI considers due dates |
| Context Awareness | `test_ai_priority.sh` | AI considers task context/tags |
| Server Processing | `test_ai_priority.sh` | Verify server-side AI execution |
| Explainable Output | `test_ai_priority.sh` | AI provides reasoning for priority |
| Calendar Integration | `test_ai_priority.sh` | AI considers calendar availability |

---

## Expected Events List

The Tasks app emits the following 12 event types for dashboard/brain integration:

| # | Event Type | Trigger | Payload |
|---|------------|---------|---------|
| 1 | `tasks.session_started` | User opens Tasks app | `{ userId, timestamp, deviceId }` |
| 2 | `tasks.list_created` | New list created | `{ listId, name, color, icon }` |
| 3 | `tasks.task_created` | New task created | `{ taskId, title, dueDate, priority, tags, listId }` |
| 4 | `tasks.task_updated` | Task modified | `{ taskId, changedFields, previousValues, newValues }` |
| 5 | `tasks.task_completed` | Task marked complete | `{ taskId, completedAt, duration }` |
| 6 | `tasks.task_deleted` | Task deleted | `{ taskId, deletedAt, reason }` |
| 7 | `tasks.subtask_created` | Subtask added | `{ subtaskId, parentTaskId, title }` |
| 8 | `tasks.subtask_completed` | Subtask marked complete | `{ subtaskId, parentTaskId, completedAt }` |
| 9 | `tasks.attachment_uploaded` | File attached to task | `{ taskId, attachmentId, blobRef, mimeType, size }` |
| 10 | `tasks.ai_priority_generated` | AI prioritization run | `{ taskIds, priorityOrder, reasoning, modelVersion }` |
| 11 | `tasks.calendar_sync_enabled` | Calendar sync turned on | `{ userId, calendarId, syncScope }` |
| 12 | `tasks.calendar_sync_disabled` | Calendar sync turned off | `{ userId, calendarId, reason }` |
| 13 | `tasks.task_synced_to_calendar` | Task synced to calendar | `{ taskId, calendarEventId, syncedAt }` |

---

## Dashboard Verification Steps

### 1. Filter Tasks Events

```bash
./verify_dashboard.sh --filter "tasks.*"
```

### 2. Validate Event Sequences

Verify the expected event flow:

1. `tasks.session_started` appears on app launch
2. `tasks.task_created` includes all required metadata
3. `tasks.task_updated` shows before/after values
4. `tasks.task_completed` includes completion timestamp
5. `tasks.ai_priority_generated` includes reasoning

### 3. Brain Query Examples

Test that the brain can answer these queries based on emitted events:

| Query | Expected Data Source |
|-------|---------------------|
| "What tasks are due today?" | `tasks.task_created` with dueDate = today |
| "What should I do next given my calendar?" | `tasks.ai_priority_generated` + calendar events |
| "How many tasks did I complete this week?" | `tasks.task_completed` count for week |
| "Show my Work list tasks" | `tasks.task_created` with listId = Work |
| "What attachments do I have on Project X?" | `tasks.attachment_uploaded` filtered by task |

### 4. Verification Checklist

- [ ] All 12 event types emitted correctly
- [ ] Event payloads contain required fields
- [ ] Events appear in dashboard within 5 seconds
- [ ] Brain queries return accurate results
- [ ] Event timestamps are accurate
- [ ] User context is properly scoped

---

## Test Execution

### Run All Tests

```bash
# Golden flow
./golden_flow.sh

# Individual feature tests
./test_events.sh
./test_lists.sh
./test_subtasks.sh
./test_ai_priority.sh

# Dashboard verification
./verify_dashboard.sh
```

### Prerequisites

- Orion test harness environment configured
- Valid test user credentials
- Tasks app installed and accessible
- Calendar app available (for sync tests)

### Environment Variables

```bash
export ORION_API_BASE="http://localhost:8080"
export ORION_TEST_USER="test@orion.local"
export ORION_TEST_TOKEN="<auth-token>"
```

---

## Troubleshooting

### Common Issues

| Issue | Solution |
|-------|----------|
| Events not appearing | Check event bus connectivity |
| Calendar sync failing | Verify calendar permissions |
| AI priority timeout | Increase timeout, check AI service |
| Attachment upload fails | Verify blob storage configuration |

### Debug Mode

```bash
DEBUG=1 ./golden_flow.sh
```
