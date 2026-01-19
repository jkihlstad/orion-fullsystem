# Day-1 Onboarding Guide

This guide walks through setting up the entire ecosystem from scratch.

## Prerequisites
- All repos cloned under `~/ecosystem/repos/`
- RAG CLI installed and configured
- Node.js, Wrangler CLI, Xcode installed

## Step 1: Run Bootstrap Script
```bash
chmod +x ~/ecosystem/bootstrap.sh
~/ecosystem/bootstrap.sh
```

## Step 2: Verify All Repos Exist
```bash
chmod +x ~/ecosystem/check_repos.sh
~/ecosystem/check_repos.sh
```

## Step 3: Start tmux Session
```bash
~/ecosystem/rag/tools/tmux_bootstrap_all.sh
```

## Step 4: Index Everything with RAG
```bash
cd ~/ecosystem/rag
source .venv/bin/activate
rag index --repo all
```

Sanity check:
```bash
rag query "EventEnvelope" --repo suite-contracts --k 8 --include_text
```

## Step 5: Start Gateway Worker Locally
In the edge-gateway-worker tmux window:
```bash
npm install
wrangler dev
```

## Step 6: Configure Local Secrets
Create `edge-gateway-worker/.dev.vars`:
```
CLERK_ISSUER=https://<your-clerk-issuer>
CLERK_JWKS_URL=https://<your-clerk-jwks-url>
ADMIN_API_KEY=dev_admin_key_123

REGISTRY_STRICT_MODE=true
REGISTRY_DEV_ALLOW_UNKNOWN=false

CONVEX_INGEST_URL=http://localhost:3210/insertBatch
CONVEX_SERVICE_TOKEN=dev_convex_token

BRAIN_QUERY_URL=http://localhost:8788/v1/query
BRAIN_SERVICE_TOKEN=dev_brain_token

SOCIAL_SIGNAL_URL=http://localhost:8790/v1/signal
SOCIAL_SERVICE_TOKEN=dev_social_token
```

## First Integrated Feature Checklist
- [ ] iOS app emits one event
- [ ] Gateway accepts + stores (D1)
- [ ] Fanout queues triggered
- [ ] Ingestion store receives event
- [ ] Dashboard can view audit list + consents
