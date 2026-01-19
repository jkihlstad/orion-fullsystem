# Window 18 — Lightweight Impact Analyzer

Answers "What breaks if I change X?" without Neo4j.

## Usage

```bash
# Free-form search
./tools/impact "EventEnvelope"

# Search for symbol (uses symbols.json)
./tools/impact --symbol OutboxUploader

# Search for eventType
./tools/impact --event finance.receipt_uploaded

# Search for endpoint
./tools/impact --endpoint /v1/events/mine

# Search for file references
./tools/impact --file suite-contracts/registry/registry.json
```

## What It Uses

- `.rag/repo_index.json` - Repo manifests
- `.rag/symbols.json` - Symbol definitions
- `suite-contracts/registry/registry.json` - Event policies
- Fast text scanning of source files

## Output

```
============================================================
IMPACT ANALYZER
============================================================

Searching for: EventEnvelope

## Registry Matches (suite-contracts)
----------------------------------------
  EventType: finance.transaction
    consentScope: finance_insights
    privacyScope: private
    fanoutTargets: ['convex', 'brain']

## Symbol Matches
----------------------------------------
### ios-sharedkit
  [s] EventEnvelope @ Sources/SharedKit/Contracts/EventEnvelope.swift:4

### edge-gateway-worker
  [i] EventEnvelope @ src/types.ts:8

## Text Matches
----------------------------------------
### ios-dashboard (5 hits)
  Data/Models/GatewayModels.swift:20
    struct EventEnvelope: Codable...

## Recommended Edit Order
----------------------------------------
  1. suite-contracts (types + registry.json)
  2. ios-sharedkit (if shared iOS code affected)
  3. edge-gateway-worker (policy enforcement + endpoints)
  4. convex-ingestion-store / brain-platform / social-backend
  5. ios-* apps (producers)
  6. ios-dashboard (consumers + UI)
```

## Daily Refresh

Keep indexes current:

```bash
./tools/daily_refresh.sh
```

This regenerates:
- Repo indexes
- Symbol maps
- Repo documentation
- (Optional) RAG vector store

## Why This Beats Neo4j

- Zero infrastructure
- Works locally, always current
- Gives direct file paths (what you need to edit)
- Pairs with /agentic wrapper
- Fast enough to run continuously
