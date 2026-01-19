# Orion Dashboard Verification Tools

This directory contains tools for verifying the Orion dashboard functionality, including event delivery, brain queries, and timeline analysis.

## Prerequisites

1. Configure environment variables in `../env` or `../.env`:
   - `GATEWAY_URL` - The Orion gateway URL
   - `ADMIN_API_KEY` - Admin API key for dashboard access
   - `CLERK_JWT` - JWT token for authenticated requests (required for brain queries)

2. Ensure the gateway is accessible from your environment.

## Tools Overview

### verify_all.sh

Runs a comprehensive verification of all dashboard functionality.

```bash
./verify_all.sh
```

**What it checks:**
- Recent events from all apps (browser, communication, finance, etc.)
- Event structure and metadata validation
- Brain query responses and citations
- Delivery status and failure detection

**Environment variables:**
- `REPORT_DIR` - Directory for reports (default: `/tmp/orion_dashboard_report`)
- `LOOKBACK_HOURS` - Hours to look back for events (default: 24)
- `VERBOSE` - Set to `true` for detailed output

**Output:**
- JSON report saved to `$REPORT_DIR/dashboard_verification_YYYYMMDD_HHMMSS.json`
- Summary displayed in terminal

---

### query_events.sh

Query events with various filters.

```bash
./query_events.sh [OPTIONS]
```

**Options:**
| Option | Description | Example |
|--------|-------------|---------|
| `--app <name>` | Filter by app | `--app browser` |
| `--type <type>` | Filter by event type | `--type pageVisit` |
| `--since <period>` | Lookback period | `--since 24h`, `--since 7d` |
| `--limit <n>` | Max events to return | `--limit 50` |
| `--json` | Output as JSON | |
| `--table` | Output as formatted table (default) | |

**Examples:**
```bash
# Browser events from last hour
./query_events.sh --app browser --since 1h

# Finance transactions as JSON
./query_events.sh --app finance --type transaction --json

# All events from last week, limit 50
./query_events.sh --since 7d --limit 50 --table
```

**Supported app filters:**
- `browser` - Browser extension events
- `communication` - Communication app events (messages, calls)
- `finance` - Finance app events (transactions, subscriptions)
- `calendar` - Calendar events
- `email` - Email events
- `tasks` - Task management events

---

### brain_queries.sh

Test brain query responses and verify citation references.

```bash
./brain_queries.sh [OPTIONS]
```

**Options:**
| Option | Description |
|--------|-------------|
| `--quiet, -q` | Minimal output for scripting |
| `--timeout <seconds>` | Query timeout (default: 30) |

**Test queries:**
1. "What sites did I browse today?" (expects browser context)
2. "Summarize my last 3 conversations" (expects communication context)
3. "What subscriptions do I have?" (expects finance context)
4. "Where did I spend the most this month?" (expects finance context)

**Verification checks:**
- HTTP 200 response
- Valid JSON response body
- Response/answer field present
- Response length reasonable (>10 chars)
- Citations present
- Event references in citations

**Output:**
- Results saved to `/tmp/orion_brain_query_results.json`
- Exit code 0 if all tests pass, 1 if any fail

---

### event_timeline.sh

Generate an event timeline with grouping and failure detection.

```bash
./event_timeline.sh [OPTIONS]
```

**Options:**
| Option | Description | Example |
|--------|-------------|---------|
| `--since, -s <period>` | Lookback period | `--since 48h` |
| `--json` | Output as JSON | |
| `--text` | Output as formatted text (default) | |
| `--failures` | Show only events with delivery failures | |
| `--group-by <field>` | Group by: app, hour, type | `--group-by hour` |

**Examples:**
```bash
# Last 48 hours timeline
./event_timeline.sh --since 48h

# JSON timeline grouped by hour
./event_timeline.sh --since 24h --json --group-by hour

# Only show failures from last week
./event_timeline.sh --since 7d --failures
```

**Text output includes:**
- Events grouped by application
- Event type counts per app
- Hourly histogram (last 12 periods)
- Delivery failures (highlighted)

---

## Expected Outputs by App

### Browser App
- Event types: `pageVisit`, `searchQuery`, `tabSwitch`, `download`
- Metadata: URL, title, timestamp, duration

### Communication App
- Event types: `messageReceived`, `messageSent`, `callStarted`, `callEnded`
- Metadata: contact, platform, timestamp, duration

### Finance App
- Event types: `transaction`, `subscription`, `accountUpdate`, `alert`
- Metadata: amount, merchant, category, account

### Calendar App
- Event types: `eventCreated`, `eventUpdated`, `reminder`
- Metadata: title, time, attendees, location

### Email App
- Event types: `emailReceived`, `emailSent`, `emailRead`
- Metadata: subject, sender/recipient, timestamp

### Tasks App
- Event types: `taskCreated`, `taskCompleted`, `taskUpdated`
- Metadata: title, dueDate, priority, project

---

## Troubleshooting

### "ADMIN_API_KEY not set"
Ensure your `.env` file contains a valid `ADMIN_API_KEY`:
```bash
export ADMIN_API_KEY="your-admin-key"
```

### "Failed to fetch events (status: 401)"
- Check that `ADMIN_API_KEY` is correct
- Verify the key has dashboard access permissions

### "Brain query failed (status: 401)"
- Set `CLERK_JWT` in your environment
- Ensure the JWT is not expired

### "No events found"
- Increase the lookback period: `--since 7d`
- Verify events are being ingested to the gateway
- Check the gateway logs for ingestion errors

### "Connection refused"
- Verify `GATEWAY_URL` is correct
- Check network connectivity to the gateway
- Ensure the gateway service is running

### "Timeout" on brain queries
- Increase timeout: `--timeout 60`
- Check brain service health
- Verify embedding service is responsive

---

## Integration with Spine Tests

These tools are integrated with the Golden Spine test harness. The `step_10_dashboard_verify.sh` script uses these utilities for comprehensive verification.

To run as part of the full spine test:
```bash
cd ../spine
./run_all.sh
```

Or run dashboard verification standalone:
```bash
./verify_all.sh
```

---

## Report Format

The JSON reports from `verify_all.sh` follow this structure:

```json
{
    "reportGeneratedAt": "2024-01-15T10:30:00Z",
    "overallStatus": "PASS",
    "durationSeconds": 45,
    "lookbackHours": 24,
    "summary": {
        "eventsChecked": 150,
        "eventsValid": 148,
        "eventsInvalid": 2,
        "appsChecked": 4,
        "brainQueriesTested": 4,
        "brainQueriesPassed": 3,
        "deliveryFailures": 0
    },
    "config": {
        "gatewayUrl": "https://gateway.orion.app",
        "reportDir": "/tmp/orion_dashboard_report"
    }
}
```

Status values:
- `PASS` - All checks passed
- `WARN` - Some issues detected but not critical
- `FAIL` - Critical issues detected
