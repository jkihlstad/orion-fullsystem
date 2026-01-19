# Finance App Test Matrix

This directory contains automated tests for the Orion Finance app integration.

## Overview

The Finance app provides personal financial management through Plaid integration, receipt scanning, subscription tracking, and AI-powered spending insights.

---

## Golden Flow Tests (FF-*)

The golden flow represents the critical user journey from authentication to daily usage.

### FF-1: Authentication
- **Purpose**: Verify silent sign-in for returning users
- **Prerequisites**: Valid user credentials, existing session token
- **Steps**:
  1. Launch Finance app
  2. Check for existing auth token
  3. Verify silent sign-in success
  4. Confirm `finance.session_started` event emitted
- **Expected**: User lands on dashboard without manual login

### FF-2: Connect Plaid
- **Purpose**: Verify Plaid Link integration for bank account connection
- **Prerequisites**: Authenticated user, Plaid sandbox credentials
- **Steps**:
  1. Initiate Plaid Link flow
  2. Select sandbox institution (e.g., Chase, Wells Fargo)
  3. Enter sandbox credentials
  4. Select accounts to link
  5. Complete OAuth redirect
- **Expected**:
  - `finance.plaid_item_linked` event emitted
  - Account(s) appear in accounts list
  - Account numbers are masked (last 4 digits only)

### FF-3: Transaction Import
- **Purpose**: Verify automatic transaction sync from linked accounts
- **Prerequisites**: At least one linked Plaid item
- **Steps**:
  1. Trigger transaction sync (automatic or manual)
  2. Wait for sync completion
  3. Verify transactions appear in feed
  4. Check transaction categorization
- **Expected**:
  - `finance.transactions_sync_completed` event emitted
  - Transactions properly categorized
  - Merchant names normalized

### FF-4: Receipt Scan
- **Purpose**: Verify receipt upload and OCR parsing
- **Prerequisites**: Test receipt image
- **Steps**:
  1. Upload receipt image (camera or gallery)
  2. Wait for OCR processing
  3. Verify parsed data extraction
  4. Confirm transaction creation
- **Expected**:
  - `finance.receipt_uploaded` event emitted
  - `finance.receipt_parsed` event with extracted data
  - `finance.transaction_created` for the receipt

---

## Feature Tests

### Income/Expense Insights
- **Test**: Verify AI-generated spending insights
- **Events**: `finance.insight_generated`
- **Validations**:
  - Weekly/monthly summaries generated
  - Category breakdown accurate
  - Anomaly detection working

### Subscription Tracking
- **Test**: Automatic subscription detection from transaction patterns
- **Events**: `finance.subscription_detected`, `finance.subscription_updated`
- **Validations**:
  - Recurring charges identified
  - Subscription cost totals accurate
  - Renewal date predictions correct

### Credit Score
- **Test**: Credit score monitoring integration
- **Events**: `finance.credit_score_refreshed`
- **Validations**:
  - Score displayed correctly
  - Score factors listed
  - Historical trend available

---

## Expected Events

All events should be emitted to the Orion brain for cross-app intelligence.

| Event | Description | Key Properties |
|-------|-------------|----------------|
| `finance.session_started` | User opened Finance app | `user_id`, `timestamp`, `auth_method` |
| `finance.plaid_item_linked` | Bank account connected via Plaid | `item_id`, `institution_id`, `account_count` |
| `finance.transactions_sync_completed` | Transaction sync finished | `item_id`, `added_count`, `modified_count`, `removed_count` |
| `finance.transaction_created` | New transaction added | `transaction_id`, `amount`, `category`, `merchant` |
| `finance.receipt_uploaded` | Receipt image uploaded | `receipt_id`, `file_size`, `mime_type` |
| `finance.receipt_parsed` | Receipt OCR completed | `receipt_id`, `merchant`, `total`, `line_items_count` |
| `finance.subscription_detected` | Recurring charge identified | `subscription_id`, `merchant`, `amount`, `frequency` |
| `finance.subscription_updated` | Subscription status changed | `subscription_id`, `previous_amount`, `new_amount` |
| `finance.insight_generated` | AI insight created | `insight_type`, `category`, `summary` |
| `finance.credit_score_refreshed` | Credit score updated | `score`, `previous_score`, `change` |

---

## Dashboard Verification Steps

After running tests, verify the following in the Orion dashboard:

### 1. Event Timeline
- Navigate to Events > Filter by `finance.*`
- Verify all expected events present
- Check event payloads contain required fields
- Confirm no PII in event properties

### 2. Transaction Sync Verification
- Check `finance.transactions_sync_completed` events
- Verify `added_count` matches expected
- Confirm sync latency within acceptable range

### 3. Receipt Parsing Verification
- Check `finance.receipt_parsed` events
- Verify merchant extraction accuracy
- Confirm total amount parsing correct

### 4. Brain Query Examples
Test these queries against the brain to verify data ingestion:

```
"What did I spend on groceries last month?"
"Show me my recurring subscriptions"
"What's my biggest expense category?"
"Compare my spending this month vs last month"
```

---

## Test Files

| File | Purpose |
|------|---------|
| `golden_flow.sh` | End-to-end golden flow automation |
| `test_events.sh` | Verify all finance events emit correctly |
| `test_plaid.sh` | Plaid integration tests |
| `test_receipts.sh` | Receipt scanning tests |
| `verify_dashboard.sh` | Dashboard verification script |

---

## Running Tests

```bash
# Run complete golden flow
./golden_flow.sh

# Run specific test suite
./test_plaid.sh
./test_receipts.sh
./test_events.sh

# Verify dashboard after tests
./verify_dashboard.sh
```

## Environment Variables

Required environment variables for testing:

```bash
ORION_API_URL=https://api.orion.dev
ORION_API_KEY=<your-api-key>
PLAID_CLIENT_ID=<sandbox-client-id>
PLAID_SECRET=<sandbox-secret>
PLAID_ENV=sandbox
TEST_USER_ID=<test-user-id>
```
