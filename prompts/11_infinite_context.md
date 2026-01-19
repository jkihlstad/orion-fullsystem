# Window 15 — "Almost Infinite Context"

Build practical infinite context by combining:
- **Ecosystem docs** (canonical system map + contracts)
- **Repo indexes** (structured manifests per repo)
- **Symbol maps** (defs/refs navigation)
- **RAG vector search** (code chunks)

## Architecture

```
User Request
    ↓
/agentic preflight wrapper
    ├── Query 0: Ecosystem docs (SYSTEM_MAP, CONTRACTS, GATEWAY_API)
    ├── Query A: repo_index.json (endpoints, eventTypes, build commands)
    ├── Query B: symbols.json (function/class/struct definitions)
    └── + Agentic protocol
    ↓
Claude sees: global context → repo context → symbols → protocol → request
```

## New Files

### ecosystem-docs/ Repository

```
repos/ecosystem-docs/
├── SYSTEM_MAP.md      # Apps, backends, data flow, golden rules
├── CONTRACTS.md       # EventEnvelope, registry.json schema
├── GATEWAY_API.md     # Full API reference
├── RUNBOOK.md         # Daily operations, troubleshooting
├── DECISIONS.md       # ADRs (architecture decisions)
└── REPOS/             # Per-repo documentation stubs
    ├── ios-finance.md
    ├── ios-dashboard.md
    ├── edge-gateway-worker.md
    └── ...
```

### Per-Repo Artifacts (in .rag/)

```
<repo>/.rag/
├── repo_index.json    # Structured manifest
└── symbols.json       # Symbol map from ctags
```

### Generator Scripts

| Script | Purpose |
|--------|---------|
| `tools/gen_repo_indexes.py` | Generate repo_index.json for all repos |
| `tools/gen_symbols_ctags.sh` | Generate symbols.json for one repo |
| `tools/gen_all_symbols.sh` | Batch generate symbols for all repos |
| `tools/gen_all_indexes.sh` | Master script: indexes + symbols |

### Preflight Wrapper

| Script | Purpose |
|--------|---------|
| `tools/claude-agentic-preflight` | Injects docs + indexes + symbols + protocol |
| `tools/install_agentic_preflight.sh` | Install the preflight wrapper |

## Installation

```bash
# 1. Generate all indexes
./tools/gen_all_indexes.sh

# 2. Install preflight wrapper
./tools/install_agentic_preflight.sh
source ~/.zshrc

# 3. (Optional) Update RAG vector store
rag index --repo all
```

## Usage

```bash
# Full preflight context (ecosystem docs + repo index + symbols + protocol)
claude "/agentic implement consent enforcement in Gateway"

# Basic mode (protocol only, no preflight)
claude-basic "/agentic add logout button"

# Regular mode (no injection)
claude "explain this function"
```

## repo_index.json Schema

```json
{
  "repo": "edge-gateway-worker",
  "path": "/Users/.../repos/edge-gateway-worker",
  "generatedAt": "2024-01-09T...",
  "typeHints": {
    "isSwift": false,
    "isWrangler": true,
    "isConvex": false,
    "isNode": true
  },
  "buildCommands": ["npm install", "wrangler dev", "wrangler deploy"],
  "keyFiles": ["README.md", "wrangler.toml", "src/index.ts"],
  "likelyEndpointFiles": ["src/endpoints/consent.ts", ...],
  "likelyEventTypeFiles": [...],
  "likelyEnvVarFiles": [...]
}
```

## symbols.json Schema

```json
{
  "ok": true,
  "repo": "edge-gateway-worker",
  "count": 234,
  "symbols": [
    {"symbol": "handleConsent", "kind": "f", "path": "src/endpoints/consent.ts", "line": 15},
    {"symbol": "EventEnvelope", "kind": "i", "path": "src/types.ts", "line": 8},
    ...
  ]
}
```

## Why This Works Better Than Fine-Tuning

1. **Always fresh** — Indexes regenerate in seconds, reflect current code
2. **Repo-aware** — Context adapts to which repo you're in
3. **Layered** — Global contracts → repo specifics → symbol nav → code chunks
4. **Efficient** — Small JSON artifacts, not massive prompts

## Regenerating Indexes

After significant code changes:

```bash
# Full regeneration
./tools/gen_all_indexes.sh

# Single repo symbols
./tools/gen_symbols_ctags.sh repos/edge-gateway-worker

# Update vector store
rag index --repo all
```

## Persistent Decision Log

Add architecture decisions to `ecosystem-docs/DECISIONS.md`:

```markdown
## ADR-007: Why We Chose X Over Y
**Decision:** ...
**Rationale:** ...
**Consequences:** ...
```

This prevents architecture drift across months of development.
