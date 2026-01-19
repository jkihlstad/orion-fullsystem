# Phase 2: Dashboard Recall Verification

This playbook verifies that events from all Phase 1 apps can be recalled from the dashboard and (optionally) queried via the Brain.

---

## Phase 2 Overview

Phase 2 validates the **recall** capability of the Orion platform:

1. **Dashboard Recall**: Verify that events from all 6 apps are visible in the dashboard
2. **Brain Queries**: Test natural language queries against stored events (if Brain is implemented)
3. **Cross-App Correlation**: Verify traceIds and timestamps are consistent across apps

### Apps Covered

| App | Event Prefix | Phase 1 Events |
|-----|--------------|----------------|
| Browser | `browser.*` | session, navigation, search, bookmark |
| Finance | `finance.*` | account, transaction, receipt |
| Calendar | `calendar.*` | permission, sync, import, create |
| Tasks | `tasks.*` | session, create, complete |
| Email | `email.*` | connect, sync, send |
| Communication | `communication.*` | call, message, contact |

---

## Pre-flight Checklist

Before running Phase 2 verification:

- [ ] **All Phase 1 golden flows have been executed**
  - `phase1-browser/golden_flow.sh`
  - `phase1-finance/golden_flow.sh`
  - `phase1-calendar/golden_flow.sh`
  - `phase1-tasks/golden_flow.sh`
  - `phase1-email/golden_flow.sh`
- [ ] Events have had time to propagate (wait 5-10 seconds after Phase 1)
- [ ] Configure `tools/.env` with valid credentials
- [ ] Dashboard is accessible and healthy

---

## Verification Scripts

### verify_all_apps.sh

Queries events for each app category and generates a summary report:

```bash
./verify_all_apps.sh
```

**Output**:
- Event counts per app
- Missing event types
- Timestamp validation
- Overall pass/fail status

### brain_queries.sh

Tests natural language queries against the Brain:

```bash
./brain_queries.sh
```

**Output**:
- Query results for each app
- Response time metrics
- Fallback message if Brain is not available

---

## Expected Event Types by App

### Browser (`browser.*`)
- `browser.session_started`
- `browser.page_visited`
- `browser.search_performed`
- `browser.bookmark_created`

### Finance (`finance.*`)
- `finance.session_started`
- `finance.account_connected`
- `finance.transaction_imported`
- `finance.receipt_captured`

### Calendar (`calendar.*`)
- `calendar.permission_granted`
- `calendar.sync_started`
- `calendar.sync_completed`
- `calendar.event_imported`
- `calendar.event_created`

### Tasks (`tasks.*`)
- `tasks.session_started`
- `tasks.task_created`
- `tasks.task_completed`

### Email (`email.*`)
- `email.session_started`
- `email.account_connected`
- `email.sync_started`
- `email.sync_completed`
- `email.message_sent`

### Communication (`communication.*`)
- `communication.session_started`
- `communication.call_started`
- `communication.call_ended`
- `communication.message_sent`

---

## Brain Query Examples

If the Brain is implemented, test these queries:

### Browser Queries
```
"What websites did I visit today?"
"Show my recent searches"
"What bookmarks do I have for work?"
```

### Finance Queries
```
"What transactions happened this week?"
"Show my connected accounts"
"What receipts did I capture?"
```

### Calendar Queries
```
"What meetings do I have tomorrow?"
"Which events were imported from Apple Calendar?"
"Show my schedule for next week"
```

### Tasks Queries
```
"What tasks are due today?"
"What did I complete this week?"
"Show my high priority tasks"
```

### Email Queries
```
"Who did I email today?"
"How many emails did I receive?"
"What was my last sent email about?"
```

### Cross-App Queries
```
"What happened at 2pm today?" (should show calendar + tasks + email)
"Summarize my workday"
"What meetings do I have and what tasks should I prepare?"
```

---

## Pass Criteria

### Minimum Requirements

For Phase 2 to pass, ALL of the following must be true:

1. **Browser Events**: At least 1 `browser.*` event found
2. **Finance Events**: At least 1 `finance.*` event found
3. **Calendar Events**: At least 1 `calendar.*` event found
4. **Tasks Events**: At least 1 `tasks.*` event found
5. **Email Events**: At least 1 `email.*` event found

### Optional (Brain)

If Brain is available:
- Queries return relevant results
- Response time < 5 seconds
- No errors in query processing

---

## Troubleshooting

### No Events Found for an App

1. Verify Phase 1 golden flow was executed for that app
2. Check event ingestion logs for errors
3. Wait for event propagation (async processing)
4. Verify auth token is valid

### Brain Queries Fail

1. Check if Brain service is running
2. Verify Brain endpoint in config
3. Check for rate limiting
4. Review Brain service logs

### Inconsistent TraceIds

1. Verify Phase 1 tests used consistent traceId format
2. Check for clock skew between services
3. Review event timestamps

---

## Files in This Directory

| File | Description |
|------|-------------|
| `README.md` | This documentation |
| `verify_all_apps.sh` | Queries and verifies events from all 6 apps |
| `brain_queries.sh` | Tests Brain queries (or reports unavailable) |
