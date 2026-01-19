# Orion 6-App Test Program Guide

## Overview

The 6-App Test Program validates the complete Orion ecosystem across six integrated applications:

1. **Dashboard** - Central hub for viewing and querying user data
2. **Browser** - Browser extension capturing browsing activity
3. **Finance** - Financial data aggregation and tracking
4. **Calendar** - Calendar event synchronization
5. **Tasks** - Task management and tracking
6. **Email** - Email activity monitoring

The test program ensures that:
- All apps can successfully ingest events to the Gateway
- Events flow through the pipeline and are stored correctly
- The Dashboard can recall and query data from all apps

---

## Test Phases

### Phase 0: Smoke Test

**Purpose:** Verify core infrastructure is operational before running app-specific tests.

**What it tests:**
- Gateway health endpoint responds
- Dashboard is reachable
- Authentication tokens are valid
- Basic API connectivity

**Script:** `phase0-smoke/smoke_dashboard_gateway.sh`

**Pass criteria:**
- Gateway `/health` returns 200
- Dashboard endpoints respond
- JWT authentication succeeds

---

### Phase 1: Edge App Golden Flows

**Purpose:** Execute the "golden path" for each edge application - the critical user journey that must always work.

#### Browser App
**Script:** `phase1-browser/golden_flow.sh`

**Events tested:**
| Event Type | Description |
|------------|-------------|
| `browser.page.visit` | User visits a webpage |
| `browser.tab.created` | New tab opened |
| `browser.tab.closed` | Tab closed |
| `browser.bookmark.created` | Bookmark added |

**Pass criteria:**
- All events ingested with 200/202 response
- Events appear in delivery status within 30s
- No validation errors

#### Finance App
**Script:** `phase1-finance/golden_flow.sh`

**Events tested:**
| Event Type | Description |
|------------|-------------|
| `finance.transaction.created` | New transaction recorded |
| `finance.account.synced` | Account data synchronized |
| `finance.balance.updated` | Account balance changed |

**Pass criteria:**
- Transaction events include required fields (amount, currency, merchant)
- Account sync completes successfully
- Events delivered to storage

#### Calendar App
**Script:** `phase1-calendar/golden_flow.sh`

**Events tested:**
| Event Type | Description |
|------------|-------------|
| `calendar.event.created` | New calendar event |
| `calendar.event.updated` | Event modified |
| `calendar.event.deleted` | Event removed |
| `calendar.sync.completed` | Calendar sync finished |

**Pass criteria:**
- Events include valid timestamps and duration
- Recurring event patterns handled correctly
- Sync events contain calendar metadata

#### Tasks App
**Script:** `phase1-tasks/golden_flow.sh`

**Events tested:**
| Event Type | Description |
|------------|-------------|
| `tasks.task.created` | New task created |
| `tasks.task.completed` | Task marked complete |
| `tasks.task.updated` | Task modified |
| `tasks.list.created` | New task list created |

**Pass criteria:**
- Task events include title and status
- Completion events reference valid task IDs
- List hierarchy preserved

#### Email App
**Script:** `phase1-email/golden_flow.sh`

**Events tested:**
| Event Type | Description |
|------------|-------------|
| `email.message.received` | Email received |
| `email.message.sent` | Email sent |
| `email.message.read` | Email marked as read |
| `email.thread.created` | New email thread |

**Pass criteria:**
- Message events include sender/recipient
- Thread IDs properly linked
- Timestamps in valid format

---

### Phase 2: Dashboard Recall Verification

**Purpose:** Verify the Dashboard can retrieve and display data from all edge apps.

**Script:** `phase2-dashboard-recall/verify_all_apps.sh`

**What it tests:**
- Brain query returns events from all 5 edge apps
- Event counts match expected minimums
- Data integrity preserved through pipeline
- Query response times within SLA

**Pass criteria:**
- Each app has at least 1 event retrievable
- Query response under 5 seconds
- No data corruption or missing fields

---

## Complete Event Type Reference

### Browser Extension Events

| Event Type | Description | Required Fields | Optional Fields |
|------------|-------------|-----------------|-----------------|
| `browser.session_started` | Extension initialized | browserName, extensionVersion | browserVersion, platform, userAgent |
| `browser.page_visited` | Page navigation | url, title | domain, referrer, tabId, visitDurationMs |
| `browser.scroll` | User scroll action | url, scrollDepthPercent | tabId, scrollPositionY, pageHeight, direction |
| `browser.click` | User click action | url, elementType | elementText, elementSelector, targetUrl, positionX, positionY |
| `browser.tab.created` | Tab opened | tabId | url, title, windowId |
| `browser.tab.closed` | Tab closed | tabId | url, durationMs |
| `browser.bookmark.created` | Bookmark added | url, title | folderId, folderName |
| `browser.search` | Search performed | query, engine | url, resultCount |
| `browser.download.started` | Download initiated | url, filename | mimeType, size |
| `browser.download.completed` | Download finished | filename, size | durationMs, path |

**Minimum Required:** 3 events (session + 2 page visits)

### Finance App Events

| Event Type | Description | Required Fields | Optional Fields |
|------------|-------------|-----------------|-----------------|
| `finance.transaction.created` | New transaction | amount, currency, date | merchant, category, accountId, description |
| `finance.account.synced` | Account data sync | accountId, institutionName | balance, accountType, lastSyncTime |
| `finance.balance.updated` | Balance change | accountId, balance, currency | previousBalance, changeAmount |
| `finance.category.assigned` | Transaction categorized | transactionId, category | previousCategory, confidence |
| `finance.plaid.linked` | Plaid connection | institutionId, institutionName | accountCount, status |
| `finance.budget.created` | Budget set up | category, amount, period | startDate, endDate |
| `finance.budget.exceeded` | Budget limit reached | category, budgetAmount, spentAmount | percentOver |
| `finance.receipt.scanned` | Receipt OCR processed | imageUrl, total | merchant, items, date |

**Minimum Required:** 2 events (transaction + account sync)

### Calendar App Events

| Event Type | Description | Required Fields | Optional Fields |
|------------|-------------|-----------------|-----------------|
| `calendar.event.created` | New event | title, startTime, endTime | location, description, attendees, calendarId |
| `calendar.event.updated` | Event modified | eventId, changes | previousValues, modifiedBy |
| `calendar.event.deleted` | Event removed | eventId | reason, deletedBy |
| `calendar.sync.completed` | Sync finished | calendarId, eventCount | duration, source |
| `calendar.reminder.fired` | Reminder triggered | eventId, reminderTime | notificationType |
| `calendar.rsvp.sent` | RSVP responded | eventId, response | message |
| `calendar.recurring.created` | Recurring series | title, recurrenceRule | exceptions |

**Minimum Required:** 2 events (event + sync)

### Tasks App Events

| Event Type | Description | Required Fields | Optional Fields |
|------------|-------------|-----------------|-----------------|
| `tasks.task.created` | New task | title | description, dueDate, priority, listId, tags |
| `tasks.task.completed` | Task done | taskId, completedAt | duration, notes |
| `tasks.task.updated` | Task modified | taskId, changes | previousValues |
| `tasks.task.deleted` | Task removed | taskId | reason |
| `tasks.list.created` | New list | name | color, icon, parentListId |
| `tasks.subtask.created` | Subtask added | parentTaskId, title | order |
| `tasks.priority.changed` | Priority updated | taskId, priority | previousPriority, reason |
| `tasks.due.reminder` | Due date reminder | taskId, dueDate | reminderType |

**Minimum Required:** 2 events (create + complete)

### Email App Events

| Event Type | Description | Required Fields | Optional Fields |
|------------|-------------|-----------------|-----------------|
| `email.message.received` | Email received | from, subject, receivedAt | to, cc, hasAttachments, size, threadId |
| `email.message.sent` | Email sent | to, subject, sentAt | cc, bcc, hasAttachments, replyToId |
| `email.message.read` | Email opened | messageId, readAt | duration |
| `email.thread.created` | New thread | subject, participants | messageCount |
| `email.attachment.downloaded` | Attachment saved | messageId, filename | size, mimeType |
| `email.label.applied` | Label/folder added | messageId, label | previousLabels |
| `email.starred` | Email starred | messageId | |
| `email.archived` | Email archived | messageId | |

**Minimum Required:** 2 events (received + sent)

---

## Test Windows Summary

### Window D: Browser Extension Tests

**Focus:** Core browsing activity capture

**Tests:**
1. Session initialization
2. Multi-page navigation (3+ URLs)
3. Scroll depth tracking
4. Click event capture
5. Tab management (open/close)
6. Bookmark creation

**Expected Events:** 6-10 per run

**Verification:** `phase1-browser/verify_in_dashboard.sh`

### Window E: Finance + Calendar Tests

**Focus:** Structured data sync and event management

**Finance Tests:**
1. Transaction ingestion
2. Account sync flow
3. Balance update tracking
4. Receipt scan (if available)

**Calendar Tests:**
1. Event creation
2. Event modification
3. Sync completion
4. Reminder verification

**Expected Events:** 4-6 per app

**Verification:**
- `phase1-finance/verify_in_dashboard.sh`
- `phase1-calendar/verify_in_dashboard.sh`

### Window F: Tasks + Email Tests

**Focus:** Productivity and communication tracking

**Tasks Tests:**
1. Task creation with metadata
2. Task completion flow
3. List management
4. Subtask handling

**Email Tests:**
1. Message received tracking
2. Message sent tracking
3. Thread correlation
4. Read status updates

**Expected Events:** 4-6 per app

**Verification:**
- `phase1-tasks/verify_in_dashboard.sh`
- `phase1-email/verify_in_dashboard.sh`

---

## Test Markers

### traceId

Every test run generates a unique `traceId` for end-to-end tracing.

**Format:** `test-{app}-{timestamp}-{random}`

**Example:** `test-browser-1704067200-abc123`

**Usage:**
```bash
# Include in event payload
{
  "traceId": "test-browser-1704067200-abc123",
  "type": "browser.page.visit",
  ...
}
```

**Purpose:**
- Track specific events through the pipeline
- Debug delivery failures
- Correlate events across services

### testRunId

Groups all events from a single test execution.

**Format:** `6app-{date}-{run_number}`

**Example:** `6app-20240101-001`

**Usage:**
```bash
# Set at start of test run
export TEST_RUN_ID="6app-$(date +%Y%m%d)-001"

# Include in all events
{
  "metadata": {
    "testRunId": "$TEST_RUN_ID"
  },
  ...
}
```

**Purpose:**
- Query all events from a specific test run
- Calculate pass/fail metrics per run
- Clean up test data after runs

---

## Quick Reference: Required Events Per App

| App | Minimum Events | Event Types Required |
|-----|----------------|---------------------|
| Browser | 3 | page.visit, tab.created, bookmark.created |
| Finance | 2 | transaction.created, account.synced |
| Calendar | 2 | event.created, sync.completed |
| Tasks | 2 | task.created, task.completed |
| Email | 2 | message.received, message.sent |
| **Total** | **11** | |

---

## "All Green" Criteria

For the 6-App test suite to pass with "All Green" status, ALL of the following must be true:

### Infrastructure
- [ ] Gateway health check returns 200
- [ ] Dashboard endpoints respond within 2s
- [ ] JWT authentication succeeds
- [ ] HMAC signing works (if configured)

### Phase 1: Edge Apps
- [ ] Browser: 3+ events ingested, all queryable
- [ ] Finance: 2+ events ingested, all queryable
- [ ] Calendar: 2+ events ingested, all queryable
- [ ] Tasks: 2+ events ingested, all queryable
- [ ] Email: 2+ events ingested, all queryable

### Phase 2: Dashboard Recall
- [ ] All 5 edge apps have events in Dashboard
- [ ] Total event count >= 11
- [ ] Event queries return within 5s SLA
- [ ] Brain queries return relevant results (if available)

### Data Integrity
- [ ] All events have valid timestamps
- [ ] TraceIds are properly formatted
- [ ] Required fields present per event type
- [ ] No duplicate event IDs

---

## Usage Examples

### Run all phases
```bash
./tools/run_6app_test.sh
```

### Run specific phase
```bash
# Smoke test only
./tools/run_6app_test.sh --phase 0

# Edge apps only
./tools/run_6app_test.sh --phase 1

# Dashboard recall only
./tools/run_6app_test.sh --phase 2
```

### Run specific app
```bash
# Browser only
./tools/run_6app_test.sh --phase 1 --app browser

# Finance only
./tools/run_6app_test.sh --phase 1 --app finance
```

### Run via spine runner
```bash
./tools/run_spine.sh --6app
```

### Full validation with report
```bash
./tools/run_full_validation.sh
```

### Generate detailed report
```bash
./tools/validation_report.sh --format both
```

---

## CI/CD Integration

### Basic CI Integration

```yaml
# GitHub Actions example
name: Orion 6-App Tests

on:
  push:
    branches: [main]
  pull_request:
  schedule:
    - cron: '0 */6 * * *'  # Every 6 hours

jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - name: Run 6-App Tests
        env:
          GATEWAY_URL: ${{ secrets.GATEWAY_URL }}
          CLERK_JWT: ${{ secrets.CLERK_JWT }}
          ADMIN_API_KEY: ${{ secrets.ADMIN_API_KEY }}
        run: |
          ./tools/ci/run_ci_tests.sh --junit results.xml

      - name: Upload Test Results
        if: always()
        uses: actions/upload-artifact@v4
        with:
          name: test-results
          path: results.xml

      - name: Publish Test Report
        if: always()
        uses: mikepenz/action-junit-report@v4
        with:
          report_paths: 'results.xml'
```

### CI Test Runner Options

```bash
# Run with JUnit XML output
./tools/ci/run_ci_tests.sh --junit /tmp/results.xml

# Run with timeout (default: 600s)
./tools/ci/run_ci_tests.sh --timeout 300

# Run specific phase
./tools/ci/run_ci_tests.sh --phase 1

# Run specific app
./tools/ci/run_ci_tests.sh --app browser

# Skip Brain queries (faster)
./tools/ci/run_ci_tests.sh --skip-brain

# Fail fast on first error
./tools/ci/run_ci_tests.sh --fail-fast

# Quiet mode (minimal output)
./tools/ci/run_ci_tests.sh --quiet
```

### Exit Codes

| Code | Meaning | CI Action |
|------|---------|-----------|
| 0 | All tests passed | Continue pipeline |
| 1 | One or more tests failed | Fail build |
| 2 | Configuration error | Fail build, check secrets |
| 3 | Timeout error | Retry or investigate |

### Environment Variables for CI

```bash
# Required
GATEWAY_URL=https://gateway-staging.orion.app
CLERK_JWT=eyJ...

# Optional but recommended
ADMIN_API_KEY=sk-admin-...
REQUEST_HMAC_SECRET=...

# Test configuration
TIMEOUT_SECONDS=600
DASHBOARD_EXPECT_EVENT_LOOKBACK_DAYS=7
```

### CircleCI Example

```yaml
version: 2.1

jobs:
  test-6app:
    docker:
      - image: cimg/base:stable
    steps:
      - checkout
      - run:
          name: Install dependencies
          command: |
            sudo apt-get update
            sudo apt-get install -y jq curl
      - run:
          name: Run 6-App Tests
          command: |
            ./tools/ci/run_ci_tests.sh --junit test-results/results.xml
          environment:
            GATEWAY_URL: ${GATEWAY_URL}
            CLERK_JWT: ${CLERK_JWT}
      - store_test_results:
          path: test-results
      - store_artifacts:
          path: /tmp/orion_validation_report.txt

workflows:
  nightly:
    triggers:
      - schedule:
          cron: "0 0 * * *"
          filters:
            branches:
              only: main
    jobs:
      - test-6app
```

### GitLab CI Example

```yaml
stages:
  - test

6app-tests:
  stage: test
  image: ubuntu:22.04
  before_script:
    - apt-get update && apt-get install -y curl jq
  script:
    - ./tools/ci/run_ci_tests.sh --junit results.xml
  variables:
    GATEWAY_URL: $GATEWAY_URL
    CLERK_JWT: $CLERK_JWT
  artifacts:
    when: always
    reports:
      junit: results.xml
    paths:
      - /tmp/orion_validation_report.txt
  rules:
    - if: $CI_PIPELINE_SOURCE == "schedule"
    - if: $CI_COMMIT_BRANCH == "main"
```

---

## Troubleshooting Guide

### Phase 0 Failures

#### Gateway health check fails
**Symptom:** `Gateway /health returned non-200`

**Possible causes:**
1. Gateway service is down
2. Network connectivity issues
3. Wrong GATEWAY_URL in environment

**Resolution:**
```bash
# Check gateway URL
echo $GATEWAY_URL

# Test manually
curl -v "$GATEWAY_URL/health"

# Verify DNS resolution
nslookup gateway-staging.orion.app
```

#### Authentication fails
**Symptom:** `401 Unauthorized`

**Possible causes:**
1. Expired JWT token
2. Missing CLERK_JWT environment variable
3. Token for wrong environment

**Resolution:**
```bash
# Check if JWT is set
echo ${CLERK_JWT:0:50}...

# Decode JWT to check expiry (requires jq)
echo $CLERK_JWT | cut -d. -f2 | base64 -d 2>/dev/null | jq .exp

# Refresh token from Clerk dashboard
```

---

### Phase 1 Failures

#### Event ingestion returns 400
**Symptom:** `400 Bad Request` on event ingest

**Possible causes:**
1. Missing required fields
2. Invalid event type
3. Schema validation failure

**Resolution:**
```bash
# Check event payload
cat /tmp/last_event.json | jq .

# Validate against schema
./tools/validate_event.sh /tmp/last_event.json

# Check Gateway logs
kubectl logs -l app=gateway -n orion --tail=100
```

#### Event not appearing in delivery status
**Symptom:** Event ingested but not delivered

**Possible causes:**
1. Pipeline delay (normal up to 30s)
2. Event rejected by processor
3. Storage write failure

**Resolution:**
```bash
# Wait and retry
sleep 30
./tools/check_delivery.sh --trace-id $TRACE_ID

# Check admin delivery endpoint
curl "$GATEWAY_URL/v1/admin/delivery/status?traceId=$TRACE_ID" \
  -H "Authorization: Bearer $ADMIN_API_KEY"

# Check processor logs
kubectl logs -l app=event-processor -n orion --tail=100
```

---

### Phase 2 Failures

#### Dashboard query returns empty
**Symptom:** Brain query returns no events

**Possible causes:**
1. Events not yet indexed
2. Query syntax incorrect
3. Wrong user context

**Resolution:**
```bash
# Wait for indexing (can take up to 60s)
sleep 60

# Query with verbose output
curl -v "$GATEWAY_URL/v1/brain/query" \
  -H "Authorization: Bearer $CLERK_JWT" \
  -H "Content-Type: application/json" \
  -d '{"query": "show my recent activity", "limit": 10}'

# Check with admin API for raw events
curl "$GATEWAY_URL/v1/events/list?limit=50" \
  -H "Authorization: Bearer $ADMIN_API_KEY"
```

#### Query timeout
**Symptom:** Brain query exceeds 5s SLA

**Possible causes:**
1. Large result set
2. Index not optimized
3. Resource constraints

**Resolution:**
```bash
# Reduce query scope
{"query": "...", "limit": 5, "timeRange": "1h"}

# Check brain service health
curl "$GATEWAY_URL/v1/brain/health"

# Monitor brain service resources
kubectl top pods -l app=brain -n orion
```

---

### Common Issues

#### Environment not loaded
**Symptom:** Variables are empty

**Resolution:**
```bash
# Source environment manually
source ./tools/env.sh

# Or use .env file
export $(cat .env | xargs)
```

#### Permission denied on scripts
**Symptom:** `Permission denied` when running scripts

**Resolution:**
```bash
chmod +x ./tools/*.sh
chmod +x ./tools/**/*.sh
```

#### jq not found
**Symptom:** `jq: command not found`

**Resolution:**
```bash
# macOS
brew install jq

# Ubuntu/Debian
sudo apt-get install jq

# CentOS/RHEL
sudo yum install jq
```

---

## Exit Codes

| Code | Meaning |
|------|---------|
| 0 | All tests passed |
| 1 | One or more tests failed |
| 2 | Configuration error |
| 3 | Network/connectivity error |
| 4 | Authentication error |

---

## Related Documentation

- [Gateway API Reference](../docs/gateway-api.md)
- [Event Schema Guide](../docs/event-schemas.md)
- [Spine Test Guide](./SPINE_TEST_GUIDE.md)
- [Environment Setup](./env.example)
- [Validation Complete Checklist](./VALIDATION_COMPLETE.md)
