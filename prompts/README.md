# Claude Code "Super Prompt Pack"

Multi-repo orchestration system for the Orion iOS + backend ecosystem.

## Quick Start

1. **Day-1 Setup**: Follow [05_day1_onboarding.md](./05_day1_onboarding.md)
2. **Run bootstrap**: `./scripts/bootstrap.sh`
3. **Verify repos**: `./scripts/check_repos.sh`
4. **Generate indexes**: `./tools/gen_all_indexes.sh`
5. **Install /agentic**: `./tools/install_agentic_v2.sh && source ~/.zshrc`
6. **Start using**: `claude "/agentic --all implement feature X"`

---

## Prompts Index

| File | Purpose | When to Use |
|------|---------|-------------|
| [01_lead_orchestrator.md](./01_lead_orchestrator.md) | Lead Orchestrator prompt | Paste in the main rag tmux window |
| [02_retrieval_checklist.md](./02_retrieval_checklist.md) | RAG-first checklist | Paste at top of every worker prompt |
| [03_worker_report_template.md](./03_worker_report_template.md) | Report template | Workers use to report back |
| [04_worker_prompts.md](./04_worker_prompts.md) | All 7 per-repo prompts | Pick the right one for each repo |
| [05_day1_onboarding.md](./05_day1_onboarding.md) | Day-1 setup guide | First-time ecosystem setup |
| [06_commit_format.md](./06_commit_format.md) | Commit message format | Standard `feat(<repo>):` style |
| [07_integration_sanity_queries.md](./07_integration_sanity_queries.md) | Final sanity checks | Lead runs after all work done |
| [08_day1_config_and_routine.md](./08_day1_config_and_routine.md) | Config & daily routine | Wrangler bindings, curl tests, routine |
| [09_sharedkit_guide.md](./09_sharedkit_guide.md) | SharedKit Swift Package | Shared iOS code across 12 apps |
| [10_agentic_wrapper.md](./10_agentic_wrapper.md) | /agentic wrapper | Auto-inject agentic protocol |
| [11_infinite_context.md](./11_infinite_context.md) | Infinite context system | Ecosystem docs + repo indexes + symbols |
| [12_agentic_power_flags.md](./12_agentic_power_flags.md) | Power flags + budgeter | --repo, --all, --contracts, --docs |
| [13_impact_analyzer.md](./13_impact_analyzer.md) | Impact analyzer | "What breaks if I change X?" |

---

## Code Templates

The following starter code has been generated:

### edge-gateway-worker/
- `migrations/0001_d1.sql` - D1 schema for events and consents
- `src/storage/d1Consents.ts` - Consent CRUD helpers
- `src/storage/d1Events.ts` - Events query helpers
- `src/endpoints/consent.ts` - GET/POST consent endpoints
- `src/endpoints/eventsMine.ts` - User audit feed endpoint
- `src/utils/respond.ts` - JSON response utility

### ios-dashboard/
- `Data/Models/GatewayModels.swift` - Models + API client
- `UI/Screens/Activity/ActivityFeedView.swift` - Activity feed UI
- `UI/Screens/Settings/ConsentSettingsView.swift` - Consent toggles UI
- `UI/Tabs/RootTabView.swift` - Tab navigation

### ios-sharedkit/
- `Package.swift` - Swift Package manifest
- `Sources/SharedKit/Contracts/` - EventEnvelope, AnyCodable, RegistryLoader
- `Sources/SharedKit/Networking/GatewayClient.swift` - Gateway API client
- `Sources/SharedKit/Outbox/` - CoreData outbox + background uploader
- `Sources/SharedKit/UI/ConsentCenterView.swift` - Reusable consent UI
- `Sources/SharedKit/AppContainer.swift` - DI container + environment

### ecosystem-docs/
- `SYSTEM_MAP.md` - Ecosystem overview, data flow, golden rules
- `CONTRACTS.md` - Canonical contract definitions
- `GATEWAY_API.md` - Full API reference
- `RUNBOOK.md` - Daily operations, troubleshooting
- `DECISIONS.md` - Non-negotiables + ADR index
- `ADRs/` - Architecture Decision Records (6 ADRs)
- `REPOS/` - Auto-generated per-repo docs (18 repos)

---

## Scripts

| Script | Purpose |
|--------|---------|
| `scripts/bootstrap.sh` | Create ecosystem directory structure |
| `scripts/check_repos.sh` | Verify all 17 repos exist |
| `scripts/dev_vars.example` | Template for Gateway `.dev.vars` |

## Tools

| Tool | Purpose |
|------|---------|
| `tools/agentic_prompt.txt` | Agentic protocol prompt text |
| `tools/claude-agentic` | Basic /agentic wrapper (protocol only) |
| `tools/claude-agentic-preflight` | V1 wrapper (docs + indexes + symbols) |
| `tools/claude-agentic-preflight-v2` | **V2 wrapper** (power flags + budgeter) |
| `tools/install_agentic.sh` | Install basic wrapper |
| `tools/install_agentic_preflight.sh` | Install V1 preflight wrapper |
| `tools/install_agentic_v2.sh` | **Install V2** (recommended) |
| `tools/gen_repo_indexes.py` | Generate repo_index.json for all repos |
| `tools/gen_symbols_ctags.sh` | Generate symbols.json for one repo |
| `tools/gen_all_symbols.sh` | Batch generate symbols |
| `tools/gen_all_indexes.sh` | Master script: indexes + symbols |
| `tools/gen_repo_docs.py` | Generate REPOS/*.md from repo_index.json |
| `tools/impact.py` | Impact analyzer ("what breaks if I change X?") |
| `tools/impact` | CLI wrapper for impact.py |
| `tools/daily_refresh.sh` | Daily refresh: indexes + symbols + docs |

---

## Ecosystem Overview

```
Repos (19 total):
├── Edge Apps (11 SwiftUI)
│   ├── ios-finance
│   ├── ios-browser
│   ├── ios-dating
│   ├── ios-social-networking
│   ├── ios-tasks
│   ├── ios-calendar
│   ├── ios-email
│   ├── ios-communication
│   ├── ios-sleep
│   ├── ios-workouts
│   └── ios-nutrition
├── Dashboard
│   └── ios-dashboard
├── Backends
│   ├── edge-gateway-worker (Cloudflare)
│   ├── brain-platform
│   ├── convex-ingestion-store
│   └── social-backend
├── Shared
│   ├── suite-contracts
│   └── ios-sharedkit (Swift Package)
└── Documentation
    └── ecosystem-docs
```

---

## Workflow

```
1. Lead Orchestrator runs rag query --repo all
2. Lead assigns tasks to repo workers (parallel)
3. Each worker:
   - Runs retrieval-first checklist
   - Edits code
   - Runs build/tests
   - Reports using template
4. Lead runs integration sanity queries
5. Lead verifies checklist complete
```

---

## Contract-First Ordering

For any schema changes, follow this order:

```
suite-contracts → edge-gateway-worker → backends → apps → dashboard
```
