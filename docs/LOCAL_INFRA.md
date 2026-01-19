# Local Infrastructure Guide

This document describes how to set up and run local infrastructure for Orion development and testing.

## Prerequisites

- Docker and Docker Compose
- Node.js 18+ (for Convex dev)
- Python 3.9+ (for scripts)
- curl (for testing)

## Quick Start

```bash
# 1. Start Neo4j
cd /path/to/Orion\ Codebase\ RAG/infra
docker-compose up -d

# 2. Verify Neo4j is running
curl -u neo4j:testpassword http://localhost:7474

# 3. Run backend smoke test
cd /path/to/Orion\ Codebase\ RAG/tools
GATEWAY_URL=http://localhost:8787 \
USER_JWT=your-jwt \
./backend_smoke.sh
```

## Neo4j (Graph Database)

### Starting Neo4j

```bash
cd /path/to/Orion\ Codebase\ RAG/infra
docker-compose up -d neo4j
```

### Default Credentials

- URL: http://localhost:7474 (browser), bolt://localhost:7687 (driver)
- Username: `neo4j`
- Password: `testpassword`

### Checking Neo4j Status

```bash
# Health check
curl -u neo4j:testpassword http://localhost:7474

# View logs
docker-compose logs -f neo4j

# Connect via browser
open http://localhost:7474
```

### Stopping Neo4j

```bash
docker-compose down        # Stop but keep data
docker-compose down -v     # Stop and remove data volumes
```

### Memory Settings

The default configuration allocates:
- Heap: 512MB initial, 1GB max
- Page cache: 512MB

For larger datasets, increase these in `docker-compose.yml`:

```yaml
environment:
  - NEO4J_dbms_memory_heap_max__size=2G
  - NEO4J_dbms_memory_pagecache_size=1G
```

## Convex (Backend Database)

### Starting Convex Dev

```bash
cd /path/to/your-convex-project
npx convex dev
```

### Environment Variables

```bash
export CONVEX_URL=https://your-deployment.convex.cloud
```

### Checking Convex Status

The backend smoke test will verify Convex connectivity if `CONVEX_URL` is set.

## Brain Service (Dev Mode)

### Starting Brain Dev

```bash
cd /path/to/orion-brain
npm run dev
# or
pnpm dev
```

This typically starts the service at `http://localhost:3000`.

### Dev Endpoint

The Brain dev endpoint for triggering event processing:

```
POST /internal/dev/consumeOnce
Content-Type: application/json

{
  "traceId": "your-trace-id"
}
```

## Environment Variables

### Required for Backend Smoke Tests

| Variable | Description | Example |
|----------|-------------|---------|
| `GATEWAY_URL` | Edge gateway base URL | `http://localhost:8787` |
| `USER_JWT` | Valid user JWT token | `eyJ...` |

### Optional

| Variable | Description | Default |
|----------|-------------|---------|
| `ADMIN_KEY` | Admin API key for gateway | (none) |
| `BRAIN_DEV_URL` | Brain service dev URL | (none) |
| `BRAIN_DEV_KEY` | Brain service dev API key | (none) |
| `CONVEX_URL` | Convex deployment URL | (none) |
| `NEO4J_URL` | Neo4j HTTP endpoint | `http://localhost:7474` |
| `NEO4J_USER` | Neo4j username | `neo4j` |
| `NEO4J_PASS` | Neo4j password | `testpassword` |

### Example .env File

Create a `.env.local` file (do not commit):

```bash
export GATEWAY_URL=http://localhost:8787
export USER_JWT=your-jwt-here
export ADMIN_KEY=your-admin-key
export BRAIN_DEV_URL=http://localhost:3000
export BRAIN_DEV_KEY=your-brain-dev-key
export CONVEX_URL=https://your-deployment.convex.cloud
export NEO4J_URL=http://localhost:7474
export NEO4J_USER=neo4j
export NEO4J_PASS=testpassword
```

Load it with:
```bash
source .env.local
```

## Running Backend Smoke Tests

### Full Test (with Brain)

```bash
source .env.local
./tools/backend_smoke.sh
```

### Infrastructure Only

```bash
GATEWAY_URL=http://localhost:8787 \
SKIP_GOLDEN_FLOW=true \
./tools/backend_smoke.sh
```

### Assert Specific traceId

```bash
./tools/neo4j_assert_trace.sh your-trace-id-here
```

### As Part of Release Check

```bash
# If BRAIN_DEV_URL is set, release_check_all.sh will run backend smoke as step [7.5/8]
./tools/release_check_backend.sh
```

## Troubleshooting

### Neo4j Won't Start

1. Check if port 7474 or 7687 is in use:
   ```bash
   lsof -i :7474
   lsof -i :7687
   ```

2. Check Docker logs:
   ```bash
   docker-compose logs neo4j
   ```

3. Reset Neo4j data:
   ```bash
   docker-compose down -v
   docker-compose up -d
   ```

### "Connection refused" Errors

1. Ensure Docker is running:
   ```bash
   docker ps
   ```

2. Check container health:
   ```bash
   docker-compose ps
   ```

3. Wait for Neo4j to fully start (can take 30-60 seconds on first run).

### Authentication Errors

1. Verify credentials:
   ```bash
   curl -u neo4j:testpassword http://localhost:7474
   ```

2. Reset password by removing data volume:
   ```bash
   docker-compose down -v
   docker-compose up -d
   ```

### JWT Errors

1. Ensure JWT is not expired
2. Decode JWT to verify format:
   ```bash
   echo "your-jwt" | cut -d. -f2 | base64 -d | python3 -m json.tool
   ```

### Brain Dev Endpoint Not Responding

1. Verify Brain is running on the expected port
2. Check Brain logs for errors
3. Ensure `BRAIN_DEV_KEY` is correct if required

### Neo4j Query Shows 0 Nodes

1. Check if event was actually ingested (look at gateway logs)
2. Verify Brain processed the event (look at Brain logs)
3. Use Neo4j browser to manually inspect data:
   ```cypher
   MATCH (n) RETURN n LIMIT 25
   ```

## Architecture

```
User App
   |
   v
Edge Gateway (Cloudflare Worker)
   |
   +---> Convex (writes events)
   |
   v
Brain Service (reads from queue, processes)
   |
   v
Neo4j (graph storage)
```

The backend smoke test validates this entire flow by:
1. Ingesting an event through the Gateway
2. Triggering Brain to process it
3. Verifying the result appears in Neo4j
