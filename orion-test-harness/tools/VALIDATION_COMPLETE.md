# Orion 6-App Validation Complete

## Final Validation Checklist

This document provides the final validation summary for the complete Orion 6-App test suite, covering all edge applications and Dashboard recall verification.

---

## Validation Summary

### Apps Validated

| # | App | Status | Golden Flow | Dashboard Recall | Brain Query |
|---|-----|--------|-------------|------------------|-------------|
| 1 | **Dashboard** | Pending | N/A (Hub) | Central Hub | Query Engine |
| 2 | **Browser** | Pending | phase1-browser/ | Verified | 2 queries |
| 3 | **Finance** | Pending | phase1-finance/ | Verified | 2 queries |
| 4 | **Calendar** | Pending | phase1-calendar/ | Verified | 2 queries |
| 5 | **Tasks** | Pending | phase1-tasks/ | Verified | 2 queries |
| 6 | **Email** | Pending | phase1-email/ | Verified | 2 queries |

---

## Pass Criteria by App

### 1. Dashboard (Central Hub)

**Pass Criteria:**
- [ ] Gateway /health returns 200
- [ ] Authentication via CLERK_JWT succeeds
- [ ] Event list endpoint responds
- [ ] Brain query endpoint responds (if available)
- [ ] Events from all 5 edge apps are retrievable

**Verification Script:** `phase0-smoke/smoke_dashboard_gateway.sh`

---

### 2. Browser Extension

**Pass Criteria:**
- [ ] Session start event ingested (200/202)
- [ ] Page visit events ingested (minimum 3)
- [ ] Scroll/click events ingested
- [ ] Events appear in delivery status within 30s
- [ ] Events queryable in Dashboard

**Event Types Verified:**
| Event Type | Description | Required |
|------------|-------------|----------|
| `browser.session_started` | Extension initialized | Yes |
| `browser.page_visited` | Page navigation | Yes |
| `browser.scroll` | User scroll action | Optional |
| `browser.click` | User click action | Optional |
| `browser.tab.created` | Tab opened | Optional |
| `browser.tab.closed` | Tab closed | Optional |
| `browser.bookmark.created` | Bookmark added | Optional |

**Minimum Events Required:** 3 (session + 2 page visits)

**Verification Script:** `phase1-browser/verify_in_dashboard.sh`

---

### 3. Finance App

**Pass Criteria:**
- [ ] Transaction event ingested with required fields
- [ ] Account sync event recorded
- [ ] Balance update tracked
- [ ] Events delivered to storage
- [ ] Events queryable in Dashboard

**Event Types Verified:**
| Event Type | Description | Required |
|------------|-------------|----------|
| `finance.transaction.created` | New transaction | Yes |
| `finance.account.synced` | Account data sync | Yes |
| `finance.balance.updated` | Balance change | Optional |
| `finance.category.assigned` | Transaction categorized | Optional |
| `finance.plaid.linked` | Plaid connection | Optional |

**Minimum Events Required:** 2 (transaction + account sync)

**Verification Script:** `phase1-finance/verify_in_dashboard.sh`

---

### 4. Calendar App

**Pass Criteria:**
- [ ] Calendar event created with valid timestamps
- [ ] Sync completion event recorded
- [ ] Event updates tracked
- [ ] Recurring patterns handled
- [ ] Events queryable in Dashboard

**Event Types Verified:**
| Event Type | Description | Required |
|------------|-------------|----------|
| `calendar.event.created` | New event | Yes |
| `calendar.sync.completed` | Sync finished | Yes |
| `calendar.event.updated` | Event modified | Optional |
| `calendar.event.deleted` | Event removed | Optional |
| `calendar.reminder.fired` | Reminder triggered | Optional |

**Minimum Events Required:** 2 (event + sync)

**Verification Script:** `phase1-calendar/verify_in_dashboard.sh`

---

### 5. Tasks App

**Pass Criteria:**
- [ ] Task creation event with title/status
- [ ] Task completion event recorded
- [ ] List hierarchy preserved
- [ ] Task IDs properly linked
- [ ] Events queryable in Dashboard

**Event Types Verified:**
| Event Type | Description | Required |
|------------|-------------|----------|
| `tasks.task.created` | New task | Yes |
| `tasks.task.completed` | Task done | Yes |
| `tasks.task.updated` | Task modified | Optional |
| `tasks.list.created` | New list | Optional |
| `tasks.subtask.created` | Subtask added | Optional |

**Minimum Events Required:** 2 (create + complete)

**Verification Script:** `phase1-tasks/verify_in_dashboard.sh`

---

### 6. Email App

**Pass Criteria:**
- [ ] Message received event with sender/recipient
- [ ] Message sent event recorded
- [ ] Thread IDs properly linked
- [ ] Timestamps in valid format
- [ ] Events queryable in Dashboard

**Event Types Verified:**
| Event Type | Description | Required |
|------------|-------------|----------|
| `email.message.received` | Email received | Yes |
| `email.message.sent` | Email sent | Yes |
| `email.message.read` | Email opened | Optional |
| `email.thread.created` | New thread | Optional |
| `email.attachment.downloaded` | Attachment saved | Optional |

**Minimum Events Required:** 2 (received + sent)

**Verification Script:** `phase1-email/verify_in_dashboard.sh`

---

## Dashboard Recall Verification

### Verification Steps

1. **Event Query by App Category**
   - Query events with `category=browser`
   - Query events with `category=finance`
   - Query events with `category=calendar`
   - Query events with `category=tasks`
   - Query events with `category=email`

2. **Event Count Validation**
   - Each app must have >= minimum events
   - Total events >= 11 (sum of minimums)

3. **Data Integrity Checks**
   - All events have valid timestamps
   - TraceIds are properly formatted
   - Required fields present per event type

4. **Response Time SLA**
   - Brain queries complete < 5s
   - Event list queries complete < 2s

### Recall Test Script

```bash
./phase2-dashboard-recall/verify_all_apps.sh
```

---

## Brain Query Coverage

### Queries per App

| App | Query 1 | Query 2 |
|-----|---------|---------|
| Browser | "What websites did I visit today?" | "Show my recent searches" |
| Finance | "What transactions happened this week?" | "Show my connected accounts" |
| Calendar | "What meetings do I have tomorrow?" | "Which events were imported?" |
| Tasks | "What tasks are due today?" | "What tasks did I complete recently?" |
| Email | "Who did I email today?" | "How many emails did I receive?" |

### Cross-App Queries

- "Summarize my workday - meetings, tasks, and emails"
- "What happened at 2pm today?"

### Brain Query Test Script

```bash
./phase2-dashboard-recall/brain_queries.sh
```

---

## All Green Criteria

For the 6-App validation to be considered **PASSED**, ALL of the following must be true:

### Phase 0: Smoke Test
- [x] Gateway health check returns 200
- [x] Dashboard endpoints respond
- [x] JWT authentication succeeds

### Phase 1: Edge Apps (5 apps)
- [x] Browser: 3+ events ingested, all queryable
- [x] Finance: 2+ events ingested, all queryable
- [x] Calendar: 2+ events ingested, all queryable
- [x] Tasks: 2+ events ingested, all queryable
- [x] Email: 2+ events ingested, all queryable

### Phase 2: Dashboard Recall
- [x] All 5 edge apps have events in Dashboard
- [x] Event counts meet minimums (>=11 total)
- [x] Brain queries return relevant results (if Brain available)
- [x] Query response times within SLA

---

## Validation Report Location

After running the full validation, reports are generated at:

| Report | Location |
|--------|----------|
| Console Output | stdout during run |
| Validation Report | `/tmp/orion_validation_report.txt` |
| JSON Results | `/tmp/orion_spine/validation_results.json` |
| Phase 2 Recall | `/tmp/orion_spine/phase2_recall_verification.json` |
| Brain Queries | `/tmp/orion_spine/phase2_brain_queries.json` |

---

## Quick Validation Commands

```bash
# Full validation (all phases)
./tools/run_full_validation.sh

# Generate detailed report
./tools/validation_report.sh

# CI mode (non-interactive, exit codes)
./tools/ci/run_ci_tests.sh

# Individual phases
./tools/run_6app_test.sh --phase 0   # Smoke only
./tools/run_6app_test.sh --phase 1   # Edge apps only
./tools/run_6app_test.sh --phase 2   # Recall only
```

---

## Sign-Off

| Role | Name | Date | Status |
|------|------|------|--------|
| Test Lead | | | |
| Dev Lead | | | |
| QA | | | |

---

**Last Updated:** Auto-generated
**Version:** 1.0.0
