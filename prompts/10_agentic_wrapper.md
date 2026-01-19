# Window 12 — /agentic Wrapper

Automatically inject a strict agentic protocol when you type `/agentic` in Claude Code commands.

## How It Works

When you type:
```bash
claude "/agentic implement receipt scan outbox"
```

The wrapper transforms it into a single message containing:
1. **Agentic protocol instruction block** (5-phase workflow)
2. **Your request** (with `/agentic` removed)

## The 5-Phase Agentic Protocol

```
(1) RESEARCH
    - Run rag query (2-3 queries)
    - List top 10 hits with repo/path + line range
    - Do NOT propose code yet

(2) PLAN
    - Step-by-step plan
    - Exact files to change
    - Success criteria and tests

(3) IMPLEMENT
    - Minimal correct change
    - Only use files found in RESEARCH
    - Contract-driven (no invented fields)

(4) REVIEW + TESTS
    - Re-run rag query for call sites
    - Check for breaking changes
    - Run build/tests

(5) REPORT
    - Change log with file paths
    - Follow-ups and integration risks
```

## Files

| File | Purpose |
|------|---------|
| `tools/agentic_prompt.txt` | The protocol prompt text |
| `tools/claude-agentic` | Basic wrapper (protocol only) |
| `tools/install_agentic.sh` | Basic installation script |

## Installation

```bash
cd tools
./install_agentic.sh
source ~/.zshrc
```

## Usage Examples

```bash
# In ios-finance
claude "/agentic implement CoreData Outbox enqueue + uploader runOnce on launch"

# In edge-gateway-worker
claude "/agentic add /v1/consent/get and /v1/consent/set, enforce registry policy"

# In ios-dashboard
claude "/agentic build ActivityFeedView consuming /v1/events/mine"
```

## Customization

### Different CLI flag format

If your claude command uses flags like `-p`:
```bash
exec claude -p "${injected}

USER REQUEST:
${cleaned}"
```

### Enforce rag query usage

Add to `agentic_prompt.txt` under RESEARCH:
```
You must include at least 2 rag query commands you would run (exact commands) and present the top 10 hits.
```
