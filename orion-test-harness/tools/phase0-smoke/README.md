# Dashboard + Gateway Smoke Test (Phase 0 - Window A)

This directory contains smoke tests that verify the basic integration between the Orion Dashboard and Gateway services.

## Preconditions Checklist

Before running smoke tests, ensure the following:

### Clerk Authentication
- [ ] Clerk application is configured and running
- [ ] JWT issuer URL matches Gateway configuration
- [ ] Valid Clerk JWT token is available (`CLERK_JWT` env var)
- [ ] Token has not expired

### Gateway Service
- [ ] Gateway is running and accessible
- [ ] `GATEWAY_URL` environment variable is set (e.g., `http://localhost:4000`)
- [ ] Health endpoint responds at `/health`
- [ ] Authentication middleware is configured for Clerk

### Dashboard Service
- [ ] Dashboard is running (typically `http://localhost:3000`)
- [ ] Dashboard is configured to use the same Gateway URL
- [ ] Silent sign-in with Clerk is working

## Environment Variables

```bash
export GATEWAY_URL="http://localhost:4000"
export CLERK_JWT="<your-clerk-jwt-token>"
```

## CLI Smoke Test Instructions

### 1. Run the Main Smoke Test

```bash
./smoke_dashboard_gateway.sh
```

This script performs the following checks:
1. **Health Check** - Verifies Gateway `/health` endpoint
2. **Consent Check** - Validates JWT authentication via `/v1/consent/get`
3. **Event Ingest** - Sends a test event with `eventType: system.smoke_test`
4. **Event List** - Retrieves recent events to verify storage

### 2. Verify Event in Dashboard

```bash
./verify_smoke_in_dashboard.sh
```

This script queries the Gateway to confirm the smoke test event is retrievable.

## Dashboard UI Smoke Test Steps

See [dashboard_ui_checklist.md](./dashboard_ui_checklist.md) for manual UI verification steps.

## Common Failure to Fix Mapping

| Symptom | Likely Cause | Fix |
|---------|--------------|-----|
| `401 Unauthorized` on `/consent/get` | JWT issuer mismatch | Verify Clerk issuer URL in Gateway config |
| `/events/ingest` returns 200 but event not listed | Endpoint version mismatch | Check Gateway routes for `/v1/events/*` |
| Dashboard empty but CLI works | UI endpoint configuration | Verify Dashboard `NEXT_PUBLIC_API_URL` |
| Event shows but detail crashes | Payload shape mismatch | Check event schema compatibility |
| `Missing curl/jq/python3` | Dependencies not installed | Install required CLI tools |
| `Connection refused` | Gateway not running | Start Gateway service |
| `GATEWAY_URL not set` | Missing env var | Export `GATEWAY_URL` |

See [troubleshooting.md](./troubleshooting.md) for detailed troubleshooting steps.

## Pass/Fail Criteria

### Pass Criteria
- All CLI smoke test steps complete without error
- Script outputs `Smoke tests passed`
- Event ID is written to `/tmp/orion_spine/smoke_eventId.txt`
- Event is visible in Dashboard UI within 30 seconds
- Event detail view renders correctly with all fields

### Fail Criteria
- Any HTTP request returns non-2xx status
- JSON parsing fails on any response
- Event cannot be retrieved after ingestion
- Dashboard shows authentication errors
- Event detail view crashes or shows malformed data

## Files in This Directory

| File | Description |
|------|-------------|
| `smoke_dashboard_gateway.sh` | Main CLI smoke test script |
| `verify_smoke_in_dashboard.sh` | Verify smoke event via API |
| `dashboard_ui_checklist.md` | Manual UI test checklist |
| `troubleshooting.md` | Detailed failure/fix mapping |
