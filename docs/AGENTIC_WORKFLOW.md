# Agentic Workflow Documentation

This document describes the `@agentic` workflow enforcement system for the Orion Codebase RAG tools.

## Overview

The `cc_agentic.sh` script wraps Claude Code calls to enforce a structured 5-step workflow when the `@agentic` tag is detected in your prompt. This ensures systematic, well-researched code changes that respect repo boundaries.

## Quick Start

### 1. Add the Shell Alias

Add this to your `~/.zshrc` (or `~/.bashrc`):

```bash
# Orion Agentic Workflow alias
export ORION_RAG_ROOT="$HOME/Documents/Orion/Orion Codebase RAG"
alias cc='$ORION_RAG_ROOT/tools/cc_agentic.sh'
```

Then reload your shell:

```bash
source ~/.zshrc
```

### 2. Basic Usage

**Normal Claude call (no workflow):**
```bash
cc "explain this function"
```

**Agentic workflow (enforced 5-step process):**
```bash
cc "@agentic add a new endpoint for user profiles"
```

## The 5-Step Workflow

When you use the `@agentic` tag, Claude is required to follow this exact workflow:

### (1) RESEARCH

- Run 2-3 RAG queries covering the task domain
- List top 10 hits for each query with repo/path + line ranges
- Identify authoritative files and repo boundaries
- Note which repos own which contracts/types
- **NO CODE CHANGES AT THIS STEP**

### (2) PLAN

- Numbered step-by-step implementation plan
- List exact file paths to modify (only from RESEARCH)
- Confirm which repo is being edited
- Define success criteria
- List validation/test commands
- Note cross-repo changes for HANDOFF

### (3) DELEGATE

Assign conceptual roles:

| Role | Responsibility |
|------|----------------|
| RESEARCH | Gather context, find dependencies, identify call sites |
| CODING | Implement minimal correct changes |
| REVIEW | Verify correctness, check edge cases, ensure no regressions |

### (4) INTEGRATE

- Verify endpoints and contracts align across repos
- Check eventTypes, payloads, API contracts for consistency
- Confirm no breaking changes to public interfaces
- Generate HANDOFF if contracts must change

### (5) DONE

Final checklist:
- [ ] All modified files listed with changes summary
- [ ] Tests run and passing
- [ ] No changes outside repo boundary
- [ ] Contract consistency verified
- [ ] Breaking changes documented
- [ ] Follow-up tasks identified

## Hard Rules

The agentic workflow enforces these non-negotiable rules:

1. **No code changes until RESEARCH and PLAN are complete**
2. **No edits outside current repo root** (enforced via REPO_ROOT)
3. **Cross-repo changes require HANDOFF**, not direct edits
4. **Never invent eventTypes or payload fields** - use only what exists in suite-contracts

## Staleness Detection

The script checks if documentation is current before allowing @agentic workflows:

### How It Works

1. The script looks for `docs/index.json` in your repo
2. If the file contains a `commit` field, it compares that to current `git HEAD`
3. If they differ, the workflow is blocked

### What Triggers Staleness

```
[cc_agentic ERROR] Documentation is STALE!
  docs/index.json was generated at commit: abc12345
  Current HEAD is:                         def67890

Please regenerate docs before running @agentic workflow:
  cd /path/to/repo && python3 tools/gen_repo_docs.py
```

### Resolving Staleness

```bash
# Regenerate docs
python3 "$ORION_RAG_ROOT/tools/gen_repo_docs.py"

# Then retry your agentic command
cc "@agentic your task here"
```

## Repo Boundary Enforcement

### Current Repo Detection

The script automatically detects your current repo by:

1. Checking if you're inside a `repos/` subdirectory
2. Falling back to `git rev-parse --show-toplevel`
3. Using current directory if neither works

### REPO_ROOT Constraint

When in @agentic mode, Claude is told:

```
RULE 2: You must NOT propose edits outside: /path/to/current/repo
RULE 3: Current repo is: repo-name
```

Any attempt to edit files outside this boundary should trigger a HANDOFF instead.

## HANDOFF Protocol

When cross-repo changes are needed, Claude outputs a HANDOFF section:

```
=== HANDOFF ===
Target Repo: suite-contracts
Reason: Need to add new eventType for user profile updates

Files to Change:
- src/eventTypes.ts
- registry/registry.json

Patch Summary:
- Add UserProfileUpdated to EventType enum
- Add schema entry to registry

Tests to Run:
- npm run validate
- npm run test
===============
```

You then:
1. Navigate to the target repo
2. Run the @agentic command there with the HANDOFF context
3. Return to your original repo to continue

## Pre-flight Checks

Before launching the workflow, `cc_agentic.sh` performs these checks:

| Check | What It Does | On Failure |
|-------|--------------|------------|
| Docs freshness | Compares docs/index.json commit to HEAD | Blocks with regeneration instructions |
| Repo docs refresh | Runs `gen_repo_docs.py` if it exists | Warns but continues |
| Contract validation | Runs `validate_contracts.py` in suite-contracts | Blocks with fix instructions |
| RAG pre-query | Runs `rag_query.sh` with your prompt | Warns but continues |

## Environment Variables

| Variable | Description | Default |
|----------|-------------|---------|
| `ORION_RAG_ROOT` | Root of Orion Codebase RAG | Script parent directory |

## File Locations

| File | Purpose |
|------|---------|
| `tools/cc_agentic.sh` | Main wrapper script |
| `tools/rag_query.sh` | Simple grep-based RAG query stub |
| `tools/gen_repo_docs.py` | Documentation generator |
| `repos/suite-contracts/tools/validate_contracts.py` | Contract validator |

## Examples

### Example 1: Adding a Feature

```bash
cd ~/repos/ios-dashboard
cc "@agentic add a widget that displays recent finance transactions"
```

Claude will:
1. RESEARCH: Query for finance transaction types, widget patterns, existing implementations
2. PLAN: List files in ios-dashboard to modify, define widget spec
3. DELEGATE: Assign research/coding/review roles
4. INTEGRATE: Verify finance eventTypes exist in suite-contracts
5. DONE: Summarize changes, list tests to run

### Example 2: Cross-Repo Change

```bash
cd ~/repos/edge-gateway-worker
cc "@agentic add a new /api/v1/profile endpoint"
```

If this requires new contracts, Claude will output:

```
=== HANDOFF ===
Target Repo: suite-contracts
Reason: Need ProfileRequest and ProfileResponse types
...
```

You then:
```bash
cd ~/repos/suite-contracts
cc "@agentic add ProfileRequest and ProfileResponse types as specified in HANDOFF"
# After that completes:
cd ~/repos/edge-gateway-worker
cc "@agentic continue with /api/v1/profile endpoint, contracts now exist"
```

## Troubleshooting

### "gen_repo_docs.py not found"

Ensure you have the full Orion Codebase RAG setup. The script requires:
- `tools/gen_repo_docs.py` for documentation generation
- `repos/` directory structure

### "Documentation is STALE"

Run the doc generator:
```bash
python3 "$ORION_RAG_ROOT/tools/gen_repo_docs.py"
```

### "Suite contracts validation FAILED"

Fix contract issues first:
```bash
cd "$ORION_RAG_ROOT/repos/suite-contracts"
python3 tools/validate_contracts.py
# Fix any reported issues
```

### Claude ignores workflow steps

If Claude skips steps, remind it:
```bash
cc "@agentic IMPORTANT: Follow the 5-step workflow exactly. Start with RESEARCH. Your task: ..."
```

## Version History

- **Window 82**: Initial implementation with 5-step workflow enforcement
