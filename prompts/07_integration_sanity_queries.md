# Integration Sanity Queries

> The Lead Orchestrator should run these after all work is complete.

```bash
rag query "registry.json" --repo suite-contracts --k 5
rag query "getEventPolicy" --repo edge-gateway-worker --k 10
rag query "/v1/events/ingest" --repo edge-gateway-worker --k 10
rag query "X-Service-Token" --repo convex-ingestion-store --k 10
rag query "BrainQueryRequest" --repo suite-contracts --k 10
rag query "/v1/query" --repo brain-platform --k 10
rag query "ConsentCenterView" --repo ios-dashboard --k 10
```

## Expected Results
- registry.json should show eventType policy mappings
- Gateway endpoints should have proper auth and redaction
- Service tokens should be validated in downstream services
- DTOs should match between contracts and implementations
