# Release Check Guide

Window 88 - Master release validation for the Orion suite.

## Overview

The release check scripts validate the entire Orion ecosystem before release:

- **`release_check_all.sh`** - Full validation including iOS builds
- **`release_check_quick.sh`** - Fast check for iteration (skips iOS)

## Quick Start

```bash
# Full release check
./tools/release_check_all.sh

# Quick check (no iOS builds)
./tools/release_check_quick.sh

# With gateway testing
GATEWAY_URL=https://gateway.orion.example.com \
USER_JWT=eyJhbGciOiJS... \
ADMIN_KEY=admin_secret_key \
./tools/release_check_all.sh
```

## What Each Step Validates

### Step 1: Suite Contracts - Generate + Validate

Runs contract generation and validation in `suite-contracts`:

- Generates `EventTypes.swift` for iOS apps
- Generates `eventTypes.ts` for TypeScript services
- Generates `EventCatalog.json` for runtime catalog
- Validates all event types have required fields
- Checks schema consistency

**Failure**: Fix issues in `suite-contracts/registry/registry.json` or event requirements.

### Step 2: Sync Generated Artifacts

Copies generated files to dependent repositories:

- `edge-gateway-worker/src/contracts/generated/eventTypes.ts`
- `ios-edge-shared/Sources/OrionEdgeKit/Generated/EventTypes.swift`
- `edge-gateway-worker/assets/EventCatalog.json`

**Failure**: Run `suite-contracts/scripts/sync_generated.sh` manually.

### Step 3: Guards

Three guard scripts that verify cross-repo consistency:

#### Event Types Registry (`guard_event_types_registered.py`)
Scans repos for event type strings and verifies they exist in the registry.

**Failure**: Add missing event types to `suite-contracts/registry/registry.json`.

#### Contracts Sync (`guard_contracts_synced.py`)
Compares SHA256 hashes of generated files between repos.

**Failure**: Re-run sync script or manually copy files.

#### Gateway Routes Docs (`guard_gateway_routes_docs.py`)
Ensures all `/v1/*` routes are documented in the routes manifest.

**Failure**: Update `edge-gateway-worker/docs/_routes.json`.

### Step 4: Edge Gateway Worker - Build + Test

TypeScript validation for the gateway:

- `npm run typecheck` - TypeScript compilation
- `npm run build` - Production build
- `npm test` - Unit tests

**Failure**: Fix TypeScript errors or test failures in `edge-gateway-worker`.

### Step 5: Golden Flow Test

End-to-end API test against a running gateway:

- Health check
- Consent endpoints
- Event ingestion
- Admin endpoints (if ADMIN_KEY provided)

**Failure**: Check gateway deployment, verify credentials.

### Step 6: iOS Builds (Full Check Only)

Builds 6 iOS apps using `xcodebuild`:

| App | Default Scheme |
|-----|----------------|
| ios-dashboard | OrionDashboard |
| ios-browser | OrionBrowser |
| ios-tasks | OrionTasks |
| ios-calendar | OrionCalendar |
| ios-finance | OrionFinance |
| ios-email | OrionEmail |

**Failure**: Check Xcode project configuration, resolve compile errors.

### Step 7: Dashboard Recall Smoke Test (Full Check Only)

Quick test of the recall/search endpoint.

**Failure**: Check Brain platform integration.

### Step 8: Final Report

Summary of all passed, failed, and skipped checks.

## Required Environment Variables

| Variable | Required For | Description |
|----------|--------------|-------------|
| `GATEWAY_URL` | Golden flow, smoke tests | Base URL of the gateway (e.g., `https://gateway.orion.example.com`) |
| `USER_JWT` | Authenticated endpoints | Clerk JWT token for user authentication |
| `ADMIN_KEY` | Admin endpoints | Admin API key for delivery status, etc. |

### Optional Scheme Overrides

Override default iOS schemes via environment:

```bash
export SCHEME_DASHBOARD=MyDashboardScheme
export SCHEME_BROWSER=MyBrowserScheme
# etc.
```

## Setting Up iOS Schemes

### Finding Available Schemes

```bash
# List schemes for a project
xcodebuild -list -project ios-dashboard/OrionDashboard.xcodeproj

# List schemes for a workspace
xcodebuild -list -workspace ios-dashboard/OrionDashboard.xcworkspace
```

### Custom Scheme Mapping

Edit `release_check_all.sh` to modify the `SCHEMES` associative array:

```bash
declare -A SCHEMES
SCHEMES["ios-dashboard"]="YourCustomScheme"
SCHEMES["ios-browser"]="AnotherScheme"
```

### Troubleshooting iOS Builds

**No Xcode project found**:
- The app may use Swift Package Manager or CocoaPods
- Check for `Package.swift` or `Podfile`

**Scheme not found**:
- List available schemes (see above)
- Update scheme mapping in script

**Signing errors**:
- Script uses `CODE_SIGNING_ALLOWED=NO` to skip signing
- For full release builds, configure signing in Xcode

## Interpreting Failures

### [FAIL] vs [SKIP]

- **[FAIL]** - Check ran but failed validation
- **[SKIP]** - Check was skipped (missing tool, env var, or directory)

### Common Failure Patterns

| Pattern | Likely Cause | Fix |
|---------|--------------|-----|
| Contract generation failed | Python dependencies | `pip install -r requirements.txt` |
| Contracts out of sync | Forgot to sync after changes | Run `sync_generated.sh` |
| Unknown event types | New event not in registry | Add to `registry.json` |
| Gateway build failed | TypeScript errors | Fix errors in `edge-gateway-worker` |
| Golden flow failed | Gateway not running | Deploy or start local gateway |
| iOS build failed | Missing scheme | Check scheme mapping |

## Quick Check vs Full Check

| Feature | Quick | Full |
|---------|-------|------|
| Contract generation | Yes | Yes |
| Artifact sync | Yes | Yes |
| Guards (3 checks) | Yes | Yes |
| Gateway build/test | Yes | Yes |
| Golden flow test | Yes | Yes |
| iOS builds (6 apps) | No | Yes |
| Recall smoke test | No | Yes |

**Use quick check** for:
- Rapid iteration during development
- CI pipelines where iOS builds are separate
- Validating contracts and gateway changes

**Use full check** for:
- Pre-release validation
- Major version releases
- After significant iOS changes

## Exit Codes

| Code | Meaning |
|------|---------|
| 0 | All checks passed |
| 1 | One or more checks failed |

## Integration with CI/CD

Example GitHub Actions workflow:

```yaml
name: Release Check

on:
  pull_request:
    branches: [main]
  push:
    branches: [main]

jobs:
  quick-check:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-python@v5
        with:
          python-version: '3.11'
      - uses: actions/setup-node@v4
        with:
          node-version: '20'
      - run: ./tools/release_check_quick.sh

  ios-builds:
    runs-on: macos-latest
    if: github.event_name == 'push'
    steps:
      - uses: actions/checkout@v4
      - run: ./tools/release_check_all.sh
```

## Related Documentation

- [AGENTIC_WORKFLOW.md](./AGENTIC_WORKFLOW.md) - Development workflow
- [RUNBOOK.md](./RUNBOOK.md) - Operational procedures
- [tools/TESTING.md](../tools/TESTING.md) - Testing strategy
