# Window 16 — /agentic Power Flags + Context Budgeter

Upgrade to the agentic wrapper with cross-repo preflight and intelligent context budgeting.

## Power Flags

| Flag | Effect |
|------|--------|
| `--repo <name>` | Override auto-detected repo |
| `--all` | Cross-repo mode: contracts + gateway + dashboard + detected repo |
| `--contracts` | Always pull suite-contracts + registry.json first |
| `--docs` | Always pull ecosystem-docs (SYSTEM_MAP, CONTRACTS, RUNBOOK) first |

## Context Budgeter

The wrapper injects context in priority order while staying under budget:

1. **Ecosystem docs** (if --docs or --all)
2. **Contracts** (if --contracts or --all)
3. **Repo indexes** (.rag/repo_index.json)
4. **Symbol maps** (.rag/symbols.json)
5. **Code search results**

Default budgets (tunable via env vars):
- `AGENTIC_CONTEXT_BUDGET=26000` - Total chars
- `AGENTIC_QUERY_BUDGET=6500` - Per-query chars
- `AGENTIC_HITS_PER_QUERY=6` - Max hits per query

## Usage Examples

### Default: repo auto-detected
```bash
claude "/agentic implement ActivityFeedView calling /v1/events/mine"
```

### Force specific repo
```bash
claude "/agentic --repo edge-gateway-worker add /v1/events/mine endpoint"
```

### Cross-repo integration mode
```bash
claude "/agentic --all add consent endpoints and wire dashboard"
```

### Always pull contracts first (recommended for event work)
```bash
claude "/agentic --contracts update event envelope or registry usage"
```

### Always pull global docs first
```bash
claude "/agentic --docs explain how the system connects end-to-end"
```

### Combine flags
```bash
claude "/agentic --all --contracts --docs ship receipt blob upload flow"
```

## Installation

```bash
./tools/install_agentic_v2.sh
source ~/.zshrc
```

## Tuning Context Budgets

Add to ~/.zshrc:
```bash
export AGENTIC_CONTEXT_BUDGET=26000  # Total injected context
export AGENTIC_QUERY_BUDGET=6500     # Per-query limit
export AGENTIC_HITS_PER_QUERY=6      # Max hits per query
```

- If Claude gets too much text: reduce budgets
- If Claude needs more evidence: increase modestly

## Why This Feels Infinite

The budgeter always injects:
1. **System map + contracts** (global truth)
2. **Repo index + symbols** (where to look)
3. **Most relevant code chunks** (evidence)

Claude sees the RIGHT context every time, not everything.

## Fallback Modes

```bash
claude-v1     # Preflight v1 (simpler, no flags)
claude-basic  # Protocol only (no preflight context)
```

## Files

| File | Purpose |
|------|---------|
| `tools/claude-agentic-preflight-v2` | Main wrapper with flags + budgeter |
| `tools/install_agentic_v2.sh` | Installation script |
| `prompts/12_agentic_power_flags.md` | This documentation |
