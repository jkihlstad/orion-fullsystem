#!/usr/bin/env bash
################################################################################
# neo4j_assert_trace.sh - Assert that a traceId exists in Neo4j
# Window 89 - Backend Smoke Tests
#
# Usage:
#   ./neo4j_assert_trace.sh <traceId>
#
# Environment Variables:
#   NEO4J_URL   - Neo4j HTTP endpoint (default: http://localhost:7474)
#   NEO4J_USER  - Neo4j username (default: neo4j)
#   NEO4J_PASS  - Neo4j password (default: testpassword)
#
# Exit Codes:
#   0 - At least one node found with traceId
#   1 - No nodes found with traceId or error
################################################################################

set -euo pipefail

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

# Configuration with defaults
NEO4J_URL="${NEO4J_URL:-http://localhost:7474}"
NEO4J_USER="${NEO4J_USER:-neo4j}"
NEO4J_PASS="${NEO4J_PASS:-testpassword}"

# Validate arguments
if [[ $# -lt 1 ]]; then
    echo -e "${RED}ERROR:${NC} traceId argument required"
    echo "Usage: $0 <traceId>"
    exit 1
fi

TRACE_ID="$1"

# Neo4j HTTP transactional endpoint
TX_ENDPOINT="${NEO4J_URL}/db/neo4j/tx/commit"

# Build the Cypher query to count nodes with the traceId
# Query matches any node with the traceId property
CYPHER_QUERY=$(cat <<EOF
{
  "statements": [
    {
      "statement": "MATCH (n) WHERE n.traceId = \$traceId RETURN count(n) AS nodeCount",
      "parameters": {
        "traceId": "$TRACE_ID"
      }
    }
  ]
}
EOF
)

# Execute the query
RESPONSE=$(curl -s -X POST \
    -H "Content-Type: application/json" \
    -H "Accept: application/json" \
    -u "${NEO4J_USER}:${NEO4J_PASS}" \
    -d "$CYPHER_QUERY" \
    "$TX_ENDPOINT" 2>/dev/null)

# Check for curl errors
if [[ -z "$RESPONSE" ]]; then
    echo -e "${RED}[FAIL]${NC} Could not connect to Neo4j at $NEO4J_URL"
    exit 1
fi

# Check for Neo4j errors in response
ERRORS=$(echo "$RESPONSE" | python3 -c "import sys,json; d=json.load(sys.stdin); print(len(d.get('errors', [])))" 2>/dev/null || echo "error")

if [[ "$ERRORS" != "0" ]]; then
    echo -e "${RED}[FAIL]${NC} Neo4j query error: $RESPONSE"
    exit 1
fi

# Extract node count from response
# Response format: {"results":[{"columns":["nodeCount"],"data":[{"row":[N],"meta":[null]}]}],"errors":[]}
NODE_COUNT=$(echo "$RESPONSE" | python3 -c "
import sys, json
try:
    data = json.load(sys.stdin)
    count = data['results'][0]['data'][0]['row'][0]
    print(count)
except (KeyError, IndexError, json.JSONDecodeError) as e:
    print('error')
" 2>/dev/null)

if [[ "$NODE_COUNT" == "error" ]]; then
    echo -e "${RED}[FAIL]${NC} Failed to parse Neo4j response"
    exit 1
fi

# Assert that at least one node exists
if [[ "$NODE_COUNT" -gt 0 ]]; then
    echo -e "${GREEN}[PASS]${NC} Found $NODE_COUNT node(s) with traceId: $TRACE_ID"
    exit 0
else
    echo -e "${RED}[FAIL]${NC} No nodes found with traceId: $TRACE_ID"
    exit 1
fi
