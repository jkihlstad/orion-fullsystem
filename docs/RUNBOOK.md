# Ecosystem RUNBOOK (Multi-Repo + Claude Code + Shared RAG)

## Repos
Edge Apps (SwiftUI):
- ios-finance
- ios-browser
- ios-dating
- ios-social-networking
- ios-tasks
- ios-calendar
- ios-email
- ios-communication
- ios-sleep
- ios-workouts
- ios-nutrition

UI:
- ios-dashboard

Backends:
- edge-gateway-worker (Cloudflare Worker: front door + D1/R2/KV + queues fanout)
- convex-ingestion-store (Convex: raw immutable event store)
- brain-platform (Neural Intelligence)
- social-backend (Opt-in social signals)

Shared:
- suite-contracts (types, eventTypes, consentScopes)

## Golden rules
1) Apps + Dashboard call ONLY the Gateway base URL (unless explicitly choosing a 2-door realtime plan).
2) Canonical payloads live in suite-contracts; no repo invents event fields.
3) Order of changes: suite-contracts -> gateway -> backends -> apps -> dashboard.
4) Every repo worker uses RAG retrieval before edits:
   - rag query "..." --repo <repo>
5) Every worker runs repo-local build/tests after changes.

## Shared RAG
- rag index --repo all
- rag index --repo ios-finance
- rag query "..." --repo all

## Integration sanity checks (fast)
- rag query "EventEnvelope" --repo suite-contracts
- rag query "/v1/events/ingest" --repo edge-gateway-worker
- rag query "insertBatch" --repo convex-ingestion-store
- rag query "/v1/query" --repo brain-platform
- rag query "/v1/brain/query" --repo ios-dashboard

---

## Build/Test Commands Per Repo

### A) SwiftUI iOS apps (edge apps + dashboard)

In each ios-* repo:

**Build (CLI)**
```bash
# From repo root
xcodebuild -scheme <SCHEME_NAME> -destination 'platform=iOS Simulator,name=iPhone 15' build
```

**Tests**
```bash
xcodebuild test -scheme <SCHEME_NAME> -destination 'platform=iOS Simulator,name=iPhone 15'
```

**Common local checks (manual)**
- login via Clerk
- create 1 event
- verify gateway returns 200
- verify D1 shows the event in /v1/events/list (admin)

### B) Cloudflare Worker repos (gateway, brain if workers, social if workers)

In edge-gateway-worker (and similarly in brain/social worker repos):

**Install + dev**
```bash
npm install
wrangler dev
```

**Deploy**
```bash
wrangler deploy
```

**Quick endpoint check**
```bash
curl https://api.yourdomain.com/health
```

### C) Convex ingestion store

In convex-ingestion-store:

**Start dev**
```bash
npm install
npx convex dev
```

**Deploy**
```bash
npx convex deploy
```

**Verify HTTP action exists**
- Confirm your ingest action path is reachable (depends on your Convex setup)
- Gateway should call it with X-Service-Token

---

## Default eventType + consentScope Map for ALL Edge Apps

### Naming rules (strict)
- eventType = "<app>.<noun>_<verb>" (lowercase app prefix)
- Never reuse another app's prefix
- Always pair each event family with a consent scope:
  - app-specific consent scope for private signals
  - social_opt_in for social/public forwarding

### A) Finance app
**Consent scopes:**
- finance_plaid
- finance_receipts
- finance_credit
- finance_insights

**Event types:**
- finance.tx_imported
- finance.tx_updated
- finance.receipt_uploaded
- finance.receipt_parsed
- finance.subscription_detected
- finance.subscription_canceled
- finance.budget_set
- finance.insight_requested
- finance.insight_feedback

### B) Browser app
**Consent scopes:**
- browser_history
- browser_bookmarks
- browser_screenshots (if used)

**Event types:**
- browser.page_viewed
- browser.search_performed
- browser.bookmark_created
- browser.download_detected

### C) Dating app
**Consent scopes:**
- dating_profile
- dating_swipes
- dating_matches

**Event types:**
- dating.profile_created
- dating.profile_updated
- dating.swipe_left
- dating.swipe_right
- dating.match_created
- dating.message_sent

### D) Social Networking app
**Consent scopes:**
- social_accounts
- social_feed
- social_posts

**Event types:**
- social.account_connected
- social.feed_item_viewed
- social.post_created
- social.post_liked
- social.comment_created

### E) Tasks app
**Consent scopes:**
- tasks_items
- tasks_reminders

**Event types:**
- tasks.task_created
- tasks.task_updated
- tasks.task_completed
- tasks.reminder_fired

### F) Calendar app
**Consent scopes:**
- calendar_events

**Event types:**
- calendar.event_created
- calendar.event_updated
- calendar.event_deleted
- calendar.availability_changed

### G) Email app
**Consent scopes:**
- email_messages
- email_metadata

**Event types:**
- email.message_received
- email.message_sent
- email.thread_labeled
- email.attachment_saved

### H) Communication app (SMS/Phone)
**Consent scopes:**
- comm_calls
- comm_sms

**Event types:**
- comm.call_started
- comm.call_ended
- comm.sms_received
- comm.sms_sent
- comm.voicemail_transcribed

### I) Sleep app
**Consent scopes:**
- sleep_sessions

**Event types:**
- sleep.session_started
- sleep.session_ended
- sleep.metric_recorded

### J) Workouts app
**Consent scopes:**
- workouts_sessions

**Event types:**
- workouts.session_started
- workouts.set_logged
- workouts.session_ended
- workouts.pr_recorded

### K) Nutrition app
**Consent scopes:**
- nutrition_meals
- nutrition_scans

**Event types:**
- nutrition.meal_logged
- nutrition.barcode_scanned
- nutrition.food_photo_captured
- nutrition.macro_estimated

---

## How the Gateway Uses This Map

- `/v1/events/ingest` infers consentScope if not provided (based on eventType prefix)
- If consent scope isn't enabled in D1 consents table, gateway rejects the event
- If privacyScope is social|public, gateway additionally requires social_opt_in
