# Ecosystem System Map

## Repository Overview

### Edge Apps (SwiftUI)
| Repo | Description |
|------|-------------|
| ios-finance | Finance app |
| ios-browser | Browser app |
| ios-dating | Dating app |
| ios-social-networking | Social networking app |
| ios-tasks | Tasks app |
| ios-calendar | Calendar app |
| ios-email | Email app |
| ios-communication | Communication app |
| ios-sleep | Sleep tracking app |
| ios-workouts | Workouts app |
| ios-nutrition | Nutrition app |

### Dashboard
| Repo | Description |
|------|-------------|
| ios-dashboard | Main dashboard UI |

### Backend Systems
| Repo | Description |
|------|-------------|
| brain-platform | Neural Intelligence Brain |
| convex-ingestion-store | Ingestion Store |
| social-backend | Social Backend |
| suite-contracts | Shared Contracts (types, DTOs, event envelopes) |

## Change Order Protocol

When changes touch multiple codebases, apply them in this order:

1. **suite-contracts** - Types, eventType names, DTOs
2. **edge-gateway-worker** - Endpoints that enforce/consume contracts
3. **convex-ingestion-store** - Accepts events
4. **brain-platform** - Query shape
5. **social-backend** - Signal shape
6. **Edge apps** - Emit/consume events
7. **ios-dashboard** - UI across all data

## Worker Roles

### A) Lead Orchestrator
- Does not code directly (except docs)
- Defines task plan + assigns to repo workers
- Verifies integration at the end
- Runs cross-repo `rag query --repo all` checks

### B) Contracts Maintainer (suite-contracts)
- Owns all shared types, eventTypes, consent scopes
- Owns request/response DTOs

### C) Gateway/API Maintainer
- Owns endpoints, auth, fanout
- Owns D1/R2/KV schema

### D) Repo Workers (each app/backend)
- Only edit their codebase
- Must retrieve first using RAG
- Must run repo build/tests

## RAG Commands

```bash
# Index all repos
rag index --repo all

# Index specific repo
rag index --repo ios-finance

# Query across all repos
rag query "search term" --repo all --k 10

# Query specific repo with snippets
rag query "search term" --repo ios-finance --k 10 --include_text

# Start HTTP server
rag serve
```

## Integration Verification Checklist

```bash
# Contract sanity
rag query "EventEnvelope" --repo suite-contracts --k 5 --include_text

# Gateway endpoints
rag query "/v1/events/ingest" --repo edge-gateway-worker --k 10
rag query "/v1/blobs/uploadUrl" --repo edge-gateway-worker --k 10

# Ingestion endpoint
rag query "insertBatch" --repo convex-ingestion-store --k 10

# Brain query endpoint
rag query "/v1/query" --repo brain-platform --k 10

# Dashboard consumes unified API
rag query "GATEWAY_BASE_URL" --repo ios-dashboard --k 10
```
