# Orion Gateway Testing Guide

## Quick Start

### 1. Start Local Development Server

```bash
cd repos/edge-gateway-worker
npm install
npx wrangler d1 migrations apply DB --local
npx wrangler dev --local --port 8787
```

### 2. Run Golden Flow Test

```bash
# Admin-only test (no JWT required):
GATEWAY_URL=http://127.0.0.1:8787 \
ADMIN_API_KEY=dev-admin-key-12345 \
./tools/golden_flow_comm.sh

# Full test with JWT:
GATEWAY_URL=http://127.0.0.1:8787 \
CLERK_JWT=your-jwt-token \
ADMIN_API_KEY=dev-admin-key-12345 \
./tools/golden_flow_comm.sh
```

---

## Getting a Clerk JWT

### Option 1: From Browser DevTools (Easiest)

1. Open your Orion app in the browser (any app that uses Clerk auth)
2. Open DevTools (F12) → Network tab
3. Trigger any authenticated API call
4. Find the request and copy the `Authorization: Bearer <token>` header value
5. The token after "Bearer " is your JWT

### Option 2: From Clerk Dashboard

1. Go to [Clerk Dashboard](https://dashboard.clerk.com)
2. Select your application
3. Go to **Users** → select a user
4. Click **Sessions** tab
5. Click on an active session to view the JWT

### Option 3: Using Clerk CLI

```bash
# Install Clerk CLI
npm install -g @clerk/clerk-cli

# Login to Clerk
clerk login

# Get a token for testing
clerk sessions get-token
```

### Option 4: Generate Test Token (Development Only)

For local development, you can create a test endpoint in your app:

```typescript
// In your Next.js/React app (development only!)
import { auth } from "@clerk/nextjs";

export async function GET() {
  const { getToken } = auth();
  const token = await getToken();
  return Response.json({ token });
}
```

Then fetch: `curl http://localhost:3000/api/dev/token`

---

## Environment Variables

### Required for edge-gateway-worker

Create `.dev.vars` in `repos/edge-gateway-worker/`:

```bash
# Admin key for admin endpoints
ADMIN_API_KEY=dev-admin-key-12345

# Clerk configuration
CLERK_ISSUER=https://careful-chicken-73.clerk.accounts.dev
CLERK_JWKS_URL=https://careful-chicken-73.clerk.accounts.dev/.well-known/jwks.json

# Twilio (optional)
TWILIO_ACCOUNT_SID=ACxxxxxx
TWILIO_API_KEY=SKxxxxxx
TWILIO_API_SECRET=your-secret
TWILIO_CONVERSATIONS_SERVICE_SID=ISxxxxxx
```

### For Golden Flow Test

```bash
export GATEWAY_URL="http://127.0.0.1:8787"
export CLERK_JWT="eyJhbG..."
export ADMIN_API_KEY="dev-admin-key-12345"
export REQUEST_HMAC_SECRET=""  # Optional
```

---

## Admin Endpoints (New)

These endpoints require `X-Admin-Key` header:

### GET /v1/admin/delivery/status

Get delivery status for a single event.

```bash
curl -H "X-Admin-Key: $ADMIN_API_KEY" \
  "$GATEWAY_URL/v1/admin/delivery/status?eventId=your-event-id"
```

Response:
```json
{
  "ok": true,
  "event": {
    "eventId": "...",
    "eventType": "communication.thread_created",
    ...
  },
  "pipeline": {
    "stored": { "d1InsertedAtMs": 1234567890 },
    "deliveries": {
      "ingestion": { "status": "delivered", ... },
      "brain": { "status": "pending", ... },
      "social": { "status": "skipped", ... }
    }
  }
}
```

### GET /v1/admin/delivery/recent

List recent deliveries.

```bash
curl -H "X-Admin-Key: $ADMIN_API_KEY" \
  "$GATEWAY_URL/v1/admin/delivery/recent?limit=50&status=failed"
```

Query params:
- `sinceMs` - Filter events since timestamp (default: 24h ago)
- `eventType` - Filter by event type
- `status` - Filter by overall status: pending|delivered|failed|skipped
- `limit` - Max results (default: 100, max: 500)

### POST /v1/admin/delivery/requeue

Requeue a failed event.

```bash
curl -X POST -H "X-Admin-Key: $ADMIN_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{"eventId":"your-event-id","reason":"manual retry"}' \
  "$GATEWAY_URL/v1/admin/delivery/requeue"
```

---

## Troubleshooting

### "Missing Authorization Bearer token"
→ You need to provide `CLERK_JWT` environment variable

### "unauthorized" from admin endpoints
→ Check that `ADMIN_API_KEY` matches `.dev.vars` and restart wrangler

### "twilio_not_configured"
→ Add Twilio credentials to `.dev.vars`

### D1 errors
→ Run migrations: `npx wrangler d1 migrations apply DB --local`
