#!/usr/bin/env bash
set -euo pipefail
need(){ command -v "$1" >/dev/null 2>&1 || { echo "Missing $1"; exit 1; }; }
need curl; need jq; need python3

: "${GATEWAY_URL:?Set GATEWAY_URL}"
: "${CLERK_JWT:?Set CLERK_JWT}"

uuid(){ python3 - <<'PY'
import uuid; print(uuid.uuid4())
PY
}
now(){ python3 - <<'PY'
import time; print(int(time.time()*1000))
PY
}

echo "== Smoke: Health =="
curl -sS "${GATEWAY_URL%/}/health" | jq -e . >/dev/null
echo "OK"

echo "== Smoke: Consent =="
curl -sS "${GATEWAY_URL%/}/v1/consent/get" \
  -H "Authorization: Bearer $CLERK_JWT" | jq -e . >/dev/null
echo "OK"

echo "== Smoke: Ingest a test event =="
EVENT_ID="$(uuid)"
TS="$(now)"
TRACE="suite-smoke-$(date +%Y%m%d)"

BODY="$(jq -n \
  --arg eid "$EVENT_ID" \
  --arg tr "$TRACE" \
  --argjson ts "$TS" \
  '{
    eventId:$eid,
    sourceApp:"dashboard",
    eventType:"system.smoke_test",
    timestampMs:$ts,
    privacyScope:"private",
    consentVersion:"current",
    idempotencyKey:$eid,
    traceId:$tr,
    payload:{note:"dashboard+gateway smoke"}
  }'
)"

curl -sS "${GATEWAY_URL%/}/v1/events/ingest" \
  -H "Authorization: Bearer $CLERK_JWT" \
  -H "Content-Type: application/json" \
  --data-binary "$BODY" | jq -e . >/dev/null

echo "Event ingested: $EVENT_ID"
mkdir -p /tmp/orion_spine
echo "$EVENT_ID" > /tmp/orion_spine/smoke_eventId.txt

echo "== Smoke: List events (latest) =="
curl -sS "${GATEWAY_URL%/}/v1/events/list?limit=5" \
  -H "Authorization: Bearer $CLERK_JWT" \
  | jq -e '.events or .data.events' >/dev/null

echo "Smoke tests passed"
