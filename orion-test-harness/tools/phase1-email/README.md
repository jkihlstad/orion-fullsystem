# Window F: Email App Test Playbook

This playbook validates the Email app integration for the Orion test harness.

---

## F1. Pre-flight Checklist

Before running any email tests, verify:

- [ ] Configure `tools/.env` or `tools/env.sh` with valid credentials:
  - `GATEWAY_URL` - Orion gateway endpoint
  - `CLERK_JWT` - Valid authentication token
  - `ADMIN_API_KEY` - Admin API key (for dashboard verification)
- [ ] Verify gateway is accessible: `curl -s $GATEWAY_URL/health`
- [ ] Ensure email sandbox/test account is configured
- [ ] Confirm NO OAuth tokens or full email bodies are logged
- [ ] Review safety constraints (see "Safety Requirements" below)

### Safety Requirements

**CRITICAL**: All email events MUST be redacted/safe:

| Data Type | Allowed | NOT Allowed |
|-----------|---------|-------------|
| Email subject (first 50 chars) | Yes | Full subject |
| Recipient refs (hashed/anonymous) | Yes | Plain email addresses |
| Message counts | Yes | Full email bodies |
| Thread refs (opaque IDs) | Yes | Thread content |
| Attachment metadata (blobRef, size) | Yes | Attachment content |
| OAuth tokens | NO | NEVER |
| Refresh tokens | NO | NEVER |

---

## F2. Golden Flow (EM-1 through EM-5)

The email golden flow validates five critical user journeys:

| Test ID | Test Name | Event(s) Emitted |
|---------|-----------|------------------|
| EM-1 | Launch + Session | `email.session_started` |
| EM-2 | Connect Email Account | `email.account_connected` (provider, accountRef) |
| EM-3 | Initial Inbox Sync | `email.sync_started`, `email.sync_completed` (counts) |
| EM-4 | Open a Thread | `email.thread_opened` (threadRef) |
| EM-5 | Send an Email | `email.message_sent` (recipientRef, subject) |

### EM-1: Launch + Session

**Purpose**: Verify email session initialization is captured.

**Steps**:
1. Launch email app
2. Initialize email session
3. Emit `email.session_started` event

**Expected Event**:
```json
{
    "type": "email.session_started",
    "traceId": "email-test-YYYYMMDD-<short>",
    "data": {
        "sessionId": "session-<uuid>",
        "deviceId": "device-001",
        "platform": "macos",
        "appVersion": "1.0.0"
    }
}
```

### EM-2: Connect Email Account

**Purpose**: Verify email account connection without exposing OAuth tokens.

**Steps**:
1. Connect email account (Gmail, IMAP, or Microsoft)
2. Emit `email.account_connected` event
3. **VERIFY**: No OAuth tokens in payload

**Expected Event**:
```json
{
    "type": "email.account_connected",
    "traceId": "email-test-YYYYMMDD-<short>",
    "data": {
        "accountRef": "account-<hash>",
        "provider": "gmail|imap|microsoft",
        "connectedAt": "2024-01-18T10:00:00Z",
        "scopes": ["read", "send"],
        "syncEnabled": true
    }
}
```

**Safety Check**: Verify NO fields contain:
- `accessToken`
- `refreshToken`
- `oauthToken`
- Plain email address

### EM-3: Initial Inbox Sync

**Purpose**: Verify email sync lifecycle with counts only (no message bodies).

**Steps**:
1. Trigger initial inbox sync
2. Emit `email.sync_started` event
3. Complete sync
4. Emit `email.sync_completed` event with counts

**Expected Events**:
```json
{
    "type": "email.sync_started",
    "traceId": "email-test-YYYYMMDD-<short>",
    "data": {
        "syncId": "sync-<uuid>",
        "accountRef": "account-<hash>",
        "syncType": "full|incremental",
        "folders": ["inbox", "sent", "drafts"]
    }
}
```

```json
{
    "type": "email.sync_completed",
    "traceId": "email-test-YYYYMMDD-<short>",
    "data": {
        "syncId": "sync-<uuid>",
        "messagesReceived": 42,
        "messagesSent": 5,
        "newThreads": 15,
        "duration": 3500,
        "status": "success"
    }
}
```

**Safety Check**: Verify NO fields contain:
- `messageBody`
- `emailContent`
- `htmlBody`
- `textBody`

### EM-4: Open a Thread

**Purpose**: Verify thread opening is captured with opaque refs.

**Steps**:
1. User taps/opens an email thread
2. Emit `email.thread_opened` event

**Expected Event**:
```json
{
    "type": "email.thread_opened",
    "traceId": "email-test-YYYYMMDD-<short>",
    "data": {
        "threadRef": "thread-<hash>",
        "accountRef": "account-<hash>",
        "messageCount": 3,
        "hasAttachments": true,
        "isUnread": false
    }
}
```

### EM-5: Send an Email

**Purpose**: Verify sent messages are captured with redacted recipient info.

**Steps**:
1. Compose and send email message
2. Emit `email.message_sent` event

**Expected Event**:
```json
{
    "type": "email.message_sent",
    "traceId": "email-test-YYYYMMDD-<short>",
    "data": {
        "messageRef": "msg-<hash>",
        "accountRef": "account-<hash>",
        "recipientRef": "recipient-<hash>",
        "recipientCount": 1,
        "subject": "Meeting Tomorrow",
        "sentAt": "2024-01-18T14:30:00Z",
        "hasAttachments": false,
        "bodyLength": 256
    }
}
```

---

## F3. Feature Tests

### Attachments

Test file: `test_send.sh`

**Events**:
- `email.attachment_uploaded` - When attachment is added
- `email.message_sent` - With `hasAttachments: true`

**Expected attachment_uploaded Event**:
```json
{
    "type": "email.attachment_uploaded",
    "data": {
        "blobRef": "blob-<uuid>",
        "messageRef": "msg-<hash>",
        "fileName": "document.pdf",
        "mimeType": "application/pdf",
        "sizeBytes": 102400
    }
}
```

### Search

Test file: `test_search.sh` (if implementing)

**Events**:
- `email.search_executed` - Search query (redacted)
- `email.search_result_opened` - User opened result

### Calendar Suggestions

Test file: `test_calendar_suggestion.sh`

**Scenario**: Email contains "Meeting tomorrow at 2pm"

**Events**:
1. `email.calendar_event_suggested` - AI detected date/time
2. `email.calendar_event_created_from_email` - User tapped "Create Event"
3. `calendar.event_created` - Corresponding calendar event

### Approval Flow (Reschedule)

Test file: `test_approval_flow.sh`

**Scenario**: User requests reschedule from email context

**Events**:
1. `email.reschedule_request_sent` - User initiated reschedule
2. `email.reschedule_request_approved` - Request was approved
3. `calendar.event_updated` - Calendar reflects change

---

## F4. Dashboard Verification

Test file: `verify_in_dashboard.sh`

### Required Verifications

1. **Filter email.* events** - All email events visible
2. **Verify all event types present** - EM-1 through EM-5
3. **Verify payloads are redacted/safe** - No tokens or bodies
4. **Brain query examples** - Test semantic queries

### Brain Query Examples

```bash
# Query for recent email activity
curl -X POST "$GATEWAY_URL/v1/brain/query" \
  -H "Authorization: Bearer $CLERK_JWT" \
  -d '{"query": "What emails did I send this week?"}'

# Query for calendar suggestions from email
curl -X POST "$GATEWAY_URL/v1/brain/query" \
  -H "Authorization: Bearer $CLERK_JWT" \
  -d '{"query": "Show me meetings suggested from emails"}'
```

---

## F5. Negative/Reliability Tests

Test file: `test_offline.sh`

### Offline Mode

1. Enable airplane mode
2. Compose and send email
3. Verify email is queued (`email.message_queued`)
4. Disable airplane mode
5. Verify email sent after reconnect (`email.message_sent`)

### Token Expiration

1. Force OAuth token expiry (sandbox)
2. Trigger sync
3. Verify reauth prompt (`email.reauth_required`)
4. Complete reauth
5. Verify sync resumes

### Error Scenarios

| Scenario | Expected Event |
|----------|----------------|
| Network timeout | `email.sync_failed` with `reason: timeout` |
| Invalid recipient | `email.send_failed` with `reason: invalid_recipient` |
| Attachment too large | `email.attachment_failed` with `reason: size_exceeded` |
| Rate limited | `email.sync_failed` with `reason: rate_limited` |

---

## F6. "Done" Criteria

The email integration is complete when ALL of the following are verified:

### Golden Flow Completion

| Event Type | Count | Required Fields |
|------------|-------|-----------------|
| `email.session_started` | >= 1 | `sessionId` |
| `email.account_connected` | >= 1 | `accountRef`, `provider` |
| `email.sync_started` | >= 1 | `syncId`, `accountRef` |
| `email.sync_completed` | >= 1 | `syncId`, counts |
| `email.thread_opened` | >= 1 | `threadRef` |
| `email.message_sent` | >= 1 | `messageRef`, `recipientRef`, `subject` |

### Safety Verification

- [ ] NO OAuth tokens in ANY payload
- [ ] NO full email bodies in ANY payload
- [ ] NO plain email addresses (use refs/hashes)
- [ ] All sensitive data properly redacted

### Feature Completion

- [ ] Attachment upload tested (`attachment_uploaded`)
- [ ] Calendar suggestion tested (`calendar_event_suggested`)
- [ ] Approval flow tested (if applicable)

### Reliability

- [ ] Offline mode tested
- [ ] Token refresh tested
- [ ] Error scenarios documented

---

## Running Tests

### Execute Golden Flow

```bash
./golden_flow.sh
```

### Run Individual Feature Tests

```bash
./test_account_connect.sh    # Account connection tests
./test_sync.sh               # Inbox sync tests
./test_send.sh               # Send email tests
./test_calendar_suggestion.sh # Calendar integration
./test_approval_flow.sh      # Reschedule approval flow
./test_offline.sh            # Offline/reliability tests
```

### Verify in Dashboard

```bash
./verify_in_dashboard.sh
```

### Run All Tests

```bash
for script in *.sh; do
    [[ "$script" != "verify_in_dashboard.sh" ]] && ./"$script"
done
./verify_in_dashboard.sh
```

---

## Expected Output (Golden Flow)

```
============================================================
  EMAIL APP - WINDOW F GOLDEN FLOW TEST
============================================================

TraceId: email-test-20240118-abc12

[EM-1] Launch + Session...
[PASS] email.session_started event ingested
       -> sessionId: session-abc123

[EM-2] Connect Email Account...
[PASS] email.account_connected event ingested
       -> provider: gmail
       -> accountRef: account-xyz789
[SAFE] No OAuth tokens in payload

[EM-3] Initial Inbox Sync...
[PASS] email.sync_started event ingested
[PASS] email.sync_completed event ingested
       -> messagesReceived: 42
       -> messagesSent: 5
[SAFE] No email bodies in payload

[EM-4] Open a Thread...
[PASS] email.thread_opened event ingested
       -> threadRef: thread-def456

[EM-5] Send an Email...
[PASS] email.message_sent event ingested
       -> recipientRef: recipient-ghi789
       -> subject: "Phase 1 Test Email"

============================================================
  SUMMARY: 6/6 events ingested successfully
  TraceId: email-test-20240118-abc12
  Safety: ALL CHECKS PASSED
============================================================
```

---

## Files in This Directory

| File | Description |
|------|-------------|
| `README.md` | This documentation (Window F specification) |
| `golden_flow.sh` | Main test script - EM-1 through EM-5 |
| `test_account_connect.sh` | Account connection tests |
| `test_sync.sh` | Inbox sync tests |
| `test_send.sh` | Send email with attachments tests |
| `test_calendar_suggestion.sh` | Calendar integration tests |
| `test_approval_flow.sh` | Reschedule approval flow tests |
| `test_offline.sh` | Offline/reliability tests |
| `verify_in_dashboard.sh` | Dashboard verification script |

---

## Troubleshooting

### Events Not Ingesting

1. Verify `CLERK_JWT` is valid and not expired
2. Check gateway connectivity
3. Review gateway logs for errors

### Safety Check Failures

1. Review event payload structure
2. Ensure no raw OAuth tokens
3. Verify email addresses are hashed/referenced

### Sync Events Missing

1. Verify sync is enabled for the account
2. Check for rate limiting from email provider
3. Review sync configuration

### Calendar Events Not Appearing

1. Verify calendar integration is enabled
2. Check for date/time parsing in email
3. Ensure calendar.event_created is emitted

### Offline Tests Failing

1. Verify device supports airplane mode toggle
2. Check queue persistence
3. Review reconnection logic
