# Day-1 Configuration & Daily Routine

## 7) D1 + R2 + KV + Queue Bindings Check

In `edge-gateway-worker/wrangler.toml`, ensure you have these bindings:

```toml
# D1 Database
[[d1_databases]]
binding = "DB"
database_name = "edge-events"
database_id = "<your-d1-id>"

# R2 Bucket (for blobs)
[[r2_buckets]]
binding = "BLOBS"
bucket_name = "edge-blobs"

# KV Namespace (idempotency)
[[kv_namespaces]]
binding = "IDEMPOTENCY"
id = "<your-kv-id>"

# Queue (fanout)
[[queues.producers]]
queue = "finance-events-fanout"
binding = "FINANCE_EVENTS_FANOUT"
```

### Bootstrap Order
If you're still bootstrapping, start with D1 only, then add:
1. D1 (required)
2. KV for idempotency
3. R2 for blob storage
4. Queue for async fanout

---

## 8) Day-1 Sanity Checks with curl

### A) Health Endpoint
```bash
curl http://127.0.0.1:8787/health
```
Expected: `{"ok":true,"ts":...}`

### B) Admin List (requires admin key)
```bash
curl -H "X-Admin-Key: dev_admin_key_123" \
  "http://127.0.0.1:8787/v1/events/list?limit=5"
```
Expected: `{"ok":true,"items":[...]}`

### C) User Endpoints (require Clerk JWT)
```bash
# These will return 401 without a valid JWT
curl http://127.0.0.1:8787/v1/events/mine
curl http://127.0.0.1:8787/v1/consent/get
```

---

## 9) First Integrated Vertical Slice

### Goal
From one iOS app (Finance is best):
1. User logs in (Clerk)
2. App queues a simple event in Outbox
3. Outbox uploads to Gateway
4. Gateway stores event in D1
5. Dashboard shows event in audit list

### Minimal Test Event (no blobs)

| Field | Value |
|-------|-------|
| EventType | `finance.budget_set` |
| ConsentScope | `finance_insights` |

**Payload:**
```json
{
  "budgetMonthly": 2500,
  "category": "discretionary"
}
```

### Checklist
- [ ] Clerk auth working in iOS app
- [ ] Outbox queues event
- [ ] Gateway receives and stores in D1
- [ ] `/v1/events/mine` returns the event
- [ ] Dashboard displays in Activity feed

---

## 10) Recommended Dashboard Audit Feed Endpoint

Currently you have `/v1/events/list` (admin-only). For a real user audit feed, add:

```
GET /v1/events/mine?since=<timestamp>&limit=<n>
```

### Rules
- JWT required
- userId inferred from JWT
- Returns redacted payloads only
- User sees only their own events

This lets Dashboard show the user their own events without admin privileges.

---

## 11) Daily Operating Routine

### Each Morning
```bash
rag index --repo all
```

### Before a Worker Edits
```bash
rag query "feature keywords" --repo <repo>
```

### After a Worker Finishes
```bash
rag index --repo <repo>
```

### Weekly
```bash
# Full re-index with fresh embeddings
rag index --repo all --force
```

---

## Quick Reference

| Task | Command |
|------|---------|
| Index all repos | `rag index --repo all` |
| Query specific repo | `rag query "keyword" --repo <repo>` |
| Start gateway dev | `cd edge-gateway-worker && wrangler dev` |
| Check D1 tables | `wrangler d1 execute edge-events --command "SELECT name FROM sqlite_master WHERE type='table'"` |
| View D1 events | `wrangler d1 execute edge-events --command "SELECT * FROM events LIMIT 5"` |
