# Finance App Test Playbook

This playbook provides comprehensive testing procedures for the Finance application's event emission and dashboard integration.

## Pre-flight Checklist

Before running any tests, verify the following:

- [ ] Orion Dashboard is running and accessible
- [ ] API endpoint is reachable (default: `http://localhost:3001/api/events`)
- [ ] `curl` and `jq` are installed
- [ ] Environment variables are set:
  - `ORION_API_URL` (optional, defaults to localhost:3001)
  - `ORION_APP_ID` (optional, defaults to "finance-app")
- [ ] Plaid sandbox credentials are configured (for Plaid link tests)
- [ ] Test receipt images are available (for receipt scan tests)

```bash
# Verify prerequisites
which curl jq
curl -s "${ORION_API_URL:-http://localhost:3001}/api/events" | head -1
```

## Golden Flow Test Sequence

The Golden Flow validates the complete Finance app user journey through four critical events:

### FI-1: Authentication / Session Start
- **Event**: `finance.session_started`
- **Purpose**: User begins finance app session
- **Key Fields**: `userId`, `sessionId`, `timestamp`

### FI-2: Plaid Link
- **Event**: `finance.plaid_item_linked`
- **Purpose**: User connects bank account via Plaid
- **Key Fields**: `item_id`, `institution_id`, `account_mask`
- **Security**: No access tokens or full account numbers

### FI-3: Transaction Sync
- **Event**: `finance.transactions_sync_completed`
- **Purpose**: Initial transaction fetch from linked accounts
- **Key Fields**: `added_count`, `modified_count`, `removed_count`, `sync_cursor`

### FI-4: Receipt Capture
- **Events**: `finance.receipt_uploaded` + `finance.receipt_parsed`
- **Purpose**: User scans receipt for expense tracking
- **Key Fields**: `blobRef`, `merchant`, `total`, `date`, `confidence`

### Running the Golden Flow

```bash
# Execute complete golden flow
./golden_flow.sh

# Expected output: 4 event IDs with shared traceId
```

## Dashboard Verification Steps

After running tests, verify events in the Orion Dashboard:

1. **Navigate to Events View**
   - Open dashboard at `http://localhost:3000`
   - Go to Events tab

2. **Filter Finance Events**
   - Set filter: `eventType startsWith "finance."`
   - Verify all four golden flow events appear

3. **Verify Event Details**
   - Click each event to expand details
   - Confirm payload structure matches expected schema
   - Verify traceId links related events

4. **Security Verification**
   - Confirm no sensitive data exposed:
     - No Plaid access tokens
     - No full account numbers
     - Account masks only (e.g., "****1234")

```bash
# Automated dashboard verification
./verify_in_dashboard.sh
```

## Pass/Fail Criteria

### Required Events (All Must Pass)

| Event | Criteria | Status |
|-------|----------|--------|
| `finance.plaid_item_linked` | Contains `item_id`, `institution_id`, `account_mask`; no access tokens | [ ] |
| `finance.transactions_sync_completed` | Contains transaction counts and sync cursor | [ ] |
| `finance.receipt_uploaded` | Contains valid `blobRef` reference | [ ] |
| `finance.receipt_parsed` | Contains `merchant`, `total`, `date`, `confidence` | [ ] |

### Validation Checks

1. **finance.plaid_item_linked**
   - `item_id` is non-empty string
   - `institution_id` matches Plaid format (e.g., "ins_*")
   - `account_mask` is 4 digits only
   - No `access_token` field present
   - No full account numbers

2. **finance.transactions_sync_completed**
   - `added_count` is integer >= 0
   - `modified_count` is integer >= 0
   - `removed_count` is integer >= 0
   - `sync_cursor` is present for pagination
   - No raw transaction IDs from bank

3. **finance.receipt_uploaded**
   - `blobRef` points to valid storage location
   - `file_type` indicates image format
   - `upload_timestamp` is valid ISO date

4. **finance.receipt_parsed**
   - `merchant` is extracted string
   - `total` is numeric value
   - `currency` is valid ISO code
   - `date` is valid date format
   - `confidence` is between 0.0 and 1.0
   - `line_items` array if available

## Individual Test Scripts

```bash
# Plaid link flow
./test_plaid_link.sh

# Transaction sync
./test_transactions.sh

# Receipt scanning
./test_receipts.sh
```

## Triage Guide

### Common Issues and Solutions

#### Issue: Events not appearing in dashboard

**Symptoms**: Scripts run successfully but events not visible

**Troubleshooting**:
1. Check API connectivity:
   ```bash
   curl -v "${ORION_API_URL:-http://localhost:3001}/api/events"
   ```
2. Verify event filter in dashboard (remove filters temporarily)
3. Check browser console for JavaScript errors
4. Verify WebSocket connection for real-time updates

#### Issue: Plaid link event missing fields

**Symptoms**: `finance.plaid_item_linked` event lacks expected data

**Troubleshooting**:
1. Verify Plaid sandbox mode is enabled
2. Check institution_id format matches Plaid conventions
3. Confirm account masking logic is applied

#### Issue: Transaction sync returns zero counts

**Symptoms**: `transactions_sync_completed` shows all counts as 0

**Troubleshooting**:
1. Verify Plaid item is properly linked first
2. Check sandbox account has transaction history
3. Confirm sync cursor handling for initial vs. incremental sync

#### Issue: Receipt parsing low confidence

**Symptoms**: `finance.receipt_parsed` confidence below 0.5

**Troubleshooting**:
1. Check receipt image quality (resolution, lighting)
2. Verify supported file formats (PNG, JPEG, PDF)
3. Test with known-good receipt images from test fixtures

#### Issue: Sensitive data in payloads

**Symptoms**: Full account numbers or tokens visible

**Troubleshooting**:
1. **CRITICAL**: This is a security issue
2. Check data masking middleware is enabled
3. Review event emission code for proper sanitization
4. Audit all finance.* event payloads

### Event Chain Dependencies

```
finance.session_started
         |
         v
finance.plaid_item_linked
         |
         v
finance.transactions_sync_completed
         |
         v
finance.transaction_created (multiple)

finance.receipt_uploaded --> finance.receipt_parsed
```

### Log Locations

- API Server: `./logs/api-server.log`
- Event Processor: `./logs/event-processor.log`
- Plaid Integration: `./logs/plaid-integration.log`

### Escalation Path

1. **L1 - Self-service**: Follow triage steps above
2. **L2 - Team support**: Check team Slack channel #finance-app-support
3. **L3 - Engineering**: Create issue in finance-app repository with:
   - Event IDs and traceId
   - Expected vs. actual behavior
   - Relevant log excerpts
