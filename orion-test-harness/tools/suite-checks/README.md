# Orion Suite-Level Shared Checks

Suite-level checks validate cross-cutting concerns across all Orion applications. These checks ensure consistency, compliance, and interoperability across the entire suite.

## Overview

| Check ID | Name | Description |
|----------|------|-------------|
| ST-1 | EventType Registry Alignment | Validates all event types used in tests are registered |
| ST-2 | Consent Enforcement | Verifies consent toggles properly block/allow functionality |
| ST-3 | Cross-App Integration | Tests data flow and consistency across applications |

## Quick Start

```bash
# Run all suite checks
./run_all_checks.sh

# Run individual checks
./check_registry.sh      # ST-1: EventType registry
./check_consent.sh       # ST-2: Consent enforcement
./check_cross_app.sh     # ST-3: Cross-app integration
```

## Check Details

### ST-1: EventType Registry Alignment (`check_registry.sh`)

Ensures all event types used in test files are properly registered in the suite contracts.

**What it checks:**
- Scans all test files for `"type":` patterns to find event types used
- Compares against `suite-contracts/registry.json` (or built-in list)
- Flags unknown/unregistered event types
- Reports missing event types that should be added to tests

**Exit codes:**
- `0`: All event types are registered
- `1`: Unknown event types found (CI failure)

**Usage:**
```bash
./check_registry.sh [--registry-file path/to/registry.json]
```

### ST-2: Consent Enforcement (`check_consent.sh`)

Tests that consent toggles properly control application functionality.

**Test scenarios:**

1. **Calendar Read Consent OFF**
   - Verifies calendar import stops
   - Expects `calendar.permission_denied` or `calendar.sync_blocked_by_consent` event

2. **Tasks AI Consent OFF**
   - Verifies app continues working
   - Verifies no AI insights are generated
   - Core task functionality remains available

3. **Browser Tracking Consent OFF**
   - Verifies browser events stop being emitted
   - No browsing history captured

**Exit codes:**
- `0`: All consent enforcement tests pass
- `1`: Consent not properly enforced

### ST-3: Cross-App Integration (`check_cross_app.sh`)

Validates data flows correctly between Orion applications.

**Test scenarios:**

1. **Task-Calendar Sync**
   - Create task with due date
   - Verify it appears in calendar

2. **Calendar-Dashboard Display**
   - Calendar event created
   - Verify it shows in dashboard feed

3. **Shared Keychain Session**
   - Verify session tokens shared across apps
   - Single sign-on works correctly

4. **userId Consistency**
   - All events from same user have consistent userId
   - Cross-app events correlate correctly

**Exit codes:**
- `0`: All cross-app integrations working
- `1`: Integration failures detected

## Running Before Releases

Suite checks should be run before every release to ensure cross-cutting concerns are validated.

### CI/CD Integration

Add to your CI pipeline:

```yaml
# GitHub Actions example
suite-checks:
  runs-on: ubuntu-latest
  steps:
    - uses: actions/checkout@v3

    - name: Run Suite Checks
      run: |
        cd tools/suite-checks
        ./run_all_checks.sh
      env:
        GATEWAY_URL: ${{ secrets.GATEWAY_URL }}
        CLERK_JWT: ${{ secrets.CLERK_JWT }}
        ADMIN_API_KEY: ${{ secrets.ADMIN_API_KEY }}
```

### Pre-Release Checklist

1. [ ] Run `./run_all_checks.sh` from suite-checks directory
2. [ ] Verify all checks pass (exit code 0)
3. [ ] Review any warnings in the output
4. [ ] If registry check fails, update `suite-contracts/registry.json`
5. [ ] If consent check fails, verify consent implementation
6. [ ] If cross-app check fails, investigate sync/integration issues

### Manual Verification

For thorough pre-release validation:

```bash
# Full spine + suite checks
cd tools
./run_spine.sh --suite-checks

# Or run separately
./run_spine.sh
cd suite-checks && ./run_all_checks.sh
```

## Configuration

### Environment Variables

Suite checks use the same environment as the Golden Spine tests:

| Variable | Description | Required |
|----------|-------------|----------|
| `GATEWAY_URL` | Orion Gateway URL | Yes |
| `CLERK_JWT` | User authentication token | Yes |
| `ADMIN_API_KEY` | Admin API key for verification | For some checks |
| `REQUEST_HMAC_SECRET` | HMAC signing secret | If enabled |

### Registry Configuration

The event type registry can be configured in two ways:

1. **External file**: `suite-contracts/registry.json`
2. **Built-in list**: Hardcoded in `check_registry.sh`

Registry JSON format:
```json
{
  "eventTypes": [
    {
      "type": "browser",
      "category": "browsing",
      "description": "Browser history events"
    },
    {
      "type": "calendar",
      "category": "meeting",
      "description": "Calendar and meeting events"
    }
  ]
}
```

## Extending Suite Checks

### Adding New Event Types

1. Add to `suite-contracts/registry.json`
2. Run `check_registry.sh` to verify

### Adding New Consent Tests

1. Edit `check_consent.sh`
2. Add new test function following existing pattern
3. Add to `run_all_consent_tests()` function

### Adding New Cross-App Tests

1. Edit `check_cross_app.sh`
2. Add new test function
3. Add to main execution

## Troubleshooting

### Registry Check Failures

```
[FAIL] Unknown event type: custom_event
```

**Solution:** Add the event type to `suite-contracts/registry.json` or verify it's not a typo.

### Consent Check Failures

```
[FAIL] Calendar still importing after consent OFF
```

**Solution:** Check consent enforcement in the calendar app. The consent toggle may not be properly blocking the import.

### Cross-App Check Failures

```
[FAIL] Task not synced to calendar
```

**Solution:** Check the sync service between tasks and calendar. Verify network connectivity and authentication.

## Reports

Suite checks generate reports in `/tmp/orion_suite/`:

- `registry_report.txt` - Event type analysis
- `consent_report.txt` - Consent test results
- `cross_app_report.txt` - Integration test results
- `summary_report.txt` - Overall summary

## Related Documentation

- [Golden Spine Tests](../spine/README.md)
- [App-Specific Tests](../app-tests/README.md)
- [Dashboard Tests](../dashboard/README.md)
