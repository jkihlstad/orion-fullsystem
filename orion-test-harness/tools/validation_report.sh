#!/usr/bin/env bash
#
# Orion Validation Report Generator
# Generates detailed reports in Markdown and JSON formats
#
# Usage: ./validation_report.sh [options]
#
# Options:
#   --format FORMAT    Output format: markdown, json, both (default: both)
#   --output DIR       Output directory (default: /tmp)
#   --live             Query live data from Gateway
#   --help             Show this help
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SPINE_STATE_DIR="/tmp/orion_spine"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

# Options
FORMAT="both"
OUTPUT_DIR="/tmp"
LIVE_QUERY=false

# Parse arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        --format) FORMAT="$2"; shift 2 ;;
        --output) OUTPUT_DIR="$2"; shift 2 ;;
        --live) LIVE_QUERY=true; shift ;;
        --help|-h)
            head -15 "$0" | grep -E "^#" | sed 's/^# *//'
            exit 0
            ;;
        *) echo "Unknown option: $1"; exit 1 ;;
    esac
done

# Source libraries
source "$SCRIPT_DIR/lib/http.sh" 2>/dev/null || true
load_env 2>/dev/null || true

# Output files
MARKDOWN_FILE="$OUTPUT_DIR/orion_validation_report.md"
JSON_FILE="$OUTPUT_DIR/orion_validation_report.json"

# Event type definitions
declare -A BROWSER_EVENTS=(
    ["browser.session_started"]="Extension initialized"
    ["browser.page_visited"]="Page navigation"
    ["browser.scroll"]="User scroll action"
    ["browser.click"]="User click action"
    ["browser.tab.created"]="Tab opened"
    ["browser.tab.closed"]="Tab closed"
    ["browser.bookmark.created"]="Bookmark added"
)

declare -A FINANCE_EVENTS=(
    ["finance.transaction.created"]="New transaction"
    ["finance.account.synced"]="Account data sync"
    ["finance.balance.updated"]="Balance change"
    ["finance.category.assigned"]="Transaction categorized"
    ["finance.plaid.linked"]="Plaid connection"
)

declare -A CALENDAR_EVENTS=(
    ["calendar.event.created"]="New event"
    ["calendar.sync.completed"]="Sync finished"
    ["calendar.event.updated"]="Event modified"
    ["calendar.event.deleted"]="Event removed"
    ["calendar.reminder.fired"]="Reminder triggered"
)

declare -A TASKS_EVENTS=(
    ["tasks.task.created"]="New task"
    ["tasks.task.completed"]="Task done"
    ["tasks.task.updated"]="Task modified"
    ["tasks.list.created"]="New list"
    ["tasks.subtask.created"]="Subtask added"
)

declare -A EMAIL_EVENTS=(
    ["email.message.received"]="Email received"
    ["email.message.sent"]="Email sent"
    ["email.message.read"]="Email opened"
    ["email.thread.created"]="New thread"
    ["email.attachment.downloaded"]="Attachment saved"
)

# Minimum required events
declare -A MINIMUM_EVENTS=(
    ["browser"]=3
    ["finance"]=2
    ["calendar"]=2
    ["tasks"]=2
    ["email"]=2
)

# Track results
declare -A EVENT_COUNTS
declare -A EVENT_DETAILS
TOTAL_EVENTS=0
MISSING_REQUIRED=""
DASHBOARD_RECALL_STATUS="Unknown"

# Query live events
query_live_events() {
    local app="$1"

    if [[ "$LIVE_QUERY" != "true" ]]; then
        return
    fi

    if [[ -z "${GATEWAY_URL:-}" ]]; then
        echo "GATEWAY_URL not set, skipping live query"
        return
    fi

    local response
    if [[ -n "${ADMIN_API_KEY:-}" ]]; then
        response=$(http_admin_get "${PATH_ADMIN_RECENT:-/v1/admin/delivery/recent}?category=${app}&limit=100" 2>/dev/null || echo '{"events":[]}')
    else
        response=$(http_get "${PATH_EVENTS_LIST:-/v1/events/list}?category=${app}&limit=100" 2>/dev/null || echo '{"events":[]}')
    fi

    local body
    body=$(get_body "$response")

    local count
    count=$(echo "$body" | jq -r '.events | length' 2>/dev/null || echo "0")
    EVENT_COUNTS["$app"]=$count
    ((TOTAL_EVENTS += count))

    # Get event type breakdown
    local breakdown
    breakdown=$(echo "$body" | jq -r '.events[].type' 2>/dev/null | sort | uniq -c | tr '\n' ';' || echo "")
    EVENT_DETAILS["$app"]="$breakdown"
}

# Load cached results
load_cached_results() {
    # Load from Phase 2 verification if available
    if [[ -f "$SPINE_STATE_DIR/phase2_recall_verification.json" ]]; then
        local data
        data=$(cat "$SPINE_STATE_DIR/phase2_recall_verification.json")

        EVENT_COUNTS["browser"]=$(echo "$data" | jq -r '.eventCounts.browser // 0')
        EVENT_COUNTS["finance"]=$(echo "$data" | jq -r '.eventCounts.finance // 0')
        EVENT_COUNTS["calendar"]=$(echo "$data" | jq -r '.eventCounts.calendar // 0')
        EVENT_COUNTS["tasks"]=$(echo "$data" | jq -r '.eventCounts.tasks // 0')
        EVENT_COUNTS["email"]=$(echo "$data" | jq -r '.eventCounts.email // 0')
        TOTAL_EVENTS=$(echo "$data" | jq -r '.totalEvents // 0')

        local failed
        failed=$(echo "$data" | jq -r '.appsFailed // 0')
        if [[ "$failed" -eq 0 ]]; then
            DASHBOARD_RECALL_STATUS="PASSED"
        else
            DASHBOARD_RECALL_STATUS="FAILED"
        fi
    fi
}

# Check for missing required events
check_missing_events() {
    for app in browser finance calendar tasks email; do
        local count=${EVENT_COUNTS[$app]:-0}
        local min=${MINIMUM_EVENTS[$app]}

        if [[ "$count" -lt "$min" ]]; then
            MISSING_REQUIRED="$MISSING_REQUIRED$app (have $count, need $min); "
        fi
    done
}

# Generate Markdown report
generate_markdown() {
    cat > "$MARKDOWN_FILE" <<EOF
# Orion 6-App Validation Report

**Generated:** $(date -u +"%Y-%m-%d %H:%M:%S UTC")
**Environment:** ${GATEWAY_URL:-not configured}
**Mode:** $([ "$LIVE_QUERY" = "true" ] && echo "Live Query" || echo "Cached Results")

---

## Executive Summary

| Metric | Value |
|--------|-------|
| Total Events | $TOTAL_EVENTS |
| Dashboard Recall | $DASHBOARD_RECALL_STATUS |
| Missing Required | ${MISSING_REQUIRED:-None} |

---

## Events by App

### Browser Extension

| Event Type | Description | Count |
|------------|-------------|-------|
EOF

    # Browser events
    for event in "${!BROWSER_EVENTS[@]}"; do
        echo "| \`$event\` | ${BROWSER_EVENTS[$event]} | - |" >> "$MARKDOWN_FILE"
    done

    cat >> "$MARKDOWN_FILE" <<EOF

**Total Browser Events:** ${EVENT_COUNTS[browser]:-0}
**Required Minimum:** ${MINIMUM_EVENTS[browser]}
**Status:** $([ "${EVENT_COUNTS[browser]:-0}" -ge "${MINIMUM_EVENTS[browser]}" ] && echo "PASS" || echo "FAIL")

---

### Finance App

| Event Type | Description | Count |
|------------|-------------|-------|
EOF

    # Finance events
    for event in "${!FINANCE_EVENTS[@]}"; do
        echo "| \`$event\` | ${FINANCE_EVENTS[$event]} | - |" >> "$MARKDOWN_FILE"
    done

    cat >> "$MARKDOWN_FILE" <<EOF

**Total Finance Events:** ${EVENT_COUNTS[finance]:-0}
**Required Minimum:** ${MINIMUM_EVENTS[finance]}
**Status:** $([ "${EVENT_COUNTS[finance]:-0}" -ge "${MINIMUM_EVENTS[finance]}" ] && echo "PASS" || echo "FAIL")

---

### Calendar App

| Event Type | Description | Count |
|------------|-------------|-------|
EOF

    # Calendar events
    for event in "${!CALENDAR_EVENTS[@]}"; do
        echo "| \`$event\` | ${CALENDAR_EVENTS[$event]} | - |" >> "$MARKDOWN_FILE"
    done

    cat >> "$MARKDOWN_FILE" <<EOF

**Total Calendar Events:** ${EVENT_COUNTS[calendar]:-0}
**Required Minimum:** ${MINIMUM_EVENTS[calendar]}
**Status:** $([ "${EVENT_COUNTS[calendar]:-0}" -ge "${MINIMUM_EVENTS[calendar]}" ] && echo "PASS" || echo "FAIL")

---

### Tasks App

| Event Type | Description | Count |
|------------|-------------|-------|
EOF

    # Tasks events
    for event in "${!TASKS_EVENTS[@]}"; do
        echo "| \`$event\` | ${TASKS_EVENTS[$event]} | - |" >> "$MARKDOWN_FILE"
    done

    cat >> "$MARKDOWN_FILE" <<EOF

**Total Tasks Events:** ${EVENT_COUNTS[tasks]:-0}
**Required Minimum:** ${MINIMUM_EVENTS[tasks]}
**Status:** $([ "${EVENT_COUNTS[tasks]:-0}" -ge "${MINIMUM_EVENTS[tasks]}" ] && echo "PASS" || echo "FAIL")

---

### Email App

| Event Type | Description | Count |
|------------|-------------|-------|
EOF

    # Email events
    for event in "${!EMAIL_EVENTS[@]}"; do
        echo "| \`$event\` | ${EMAIL_EVENTS[$event]} | - |" >> "$MARKDOWN_FILE"
    done

    cat >> "$MARKDOWN_FILE" <<EOF

**Total Email Events:** ${EVENT_COUNTS[email]:-0}
**Required Minimum:** ${MINIMUM_EVENTS[email]}
**Status:** $([ "${EVENT_COUNTS[email]:-0}" -ge "${MINIMUM_EVENTS[email]}" ] && echo "PASS" || echo "FAIL")

---

## Dashboard Recall Status

| App | Events Found | Minimum Required | Status |
|-----|--------------|------------------|--------|
| Browser | ${EVENT_COUNTS[browser]:-0} | ${MINIMUM_EVENTS[browser]} | $([ "${EVENT_COUNTS[browser]:-0}" -ge "${MINIMUM_EVENTS[browser]}" ] && echo "PASS" || echo "FAIL") |
| Finance | ${EVENT_COUNTS[finance]:-0} | ${MINIMUM_EVENTS[finance]} | $([ "${EVENT_COUNTS[finance]:-0}" -ge "${MINIMUM_EVENTS[finance]}" ] && echo "PASS" || echo "FAIL") |
| Calendar | ${EVENT_COUNTS[calendar]:-0} | ${MINIMUM_EVENTS[calendar]} | $([ "${EVENT_COUNTS[calendar]:-0}" -ge "${MINIMUM_EVENTS[calendar]}" ] && echo "PASS" || echo "FAIL") |
| Tasks | ${EVENT_COUNTS[tasks]:-0} | ${MINIMUM_EVENTS[tasks]} | $([ "${EVENT_COUNTS[tasks]:-0}" -ge "${MINIMUM_EVENTS[tasks]}" ] && echo "PASS" || echo "FAIL") |
| Email | ${EVENT_COUNTS[email]:-0} | ${MINIMUM_EVENTS[email]} | $([ "${EVENT_COUNTS[email]:-0}" -ge "${MINIMUM_EVENTS[email]}" ] && echo "PASS" || echo "FAIL") |

**Overall Recall Status:** $DASHBOARD_RECALL_STATUS

---

## Missing Required Events

EOF

    if [[ -z "$MISSING_REQUIRED" ]]; then
        echo "No missing required events. All apps meet minimum event thresholds." >> "$MARKDOWN_FILE"
    else
        echo "The following apps are missing required events:" >> "$MARKDOWN_FILE"
        echo "" >> "$MARKDOWN_FILE"
        echo "$MISSING_REQUIRED" | tr ';' '\n' | while read -r line; do
            [[ -n "$line" ]] && echo "- $line" >> "$MARKDOWN_FILE"
        done
    fi

    cat >> "$MARKDOWN_FILE" <<EOF

---

## Brain Query Coverage

| App | Queries | Status |
|-----|---------|--------|
| Browser | 2 | $([ -f "$SPINE_STATE_DIR/phase2_brain_queries.json" ] && echo "Tested" || echo "Not Run") |
| Finance | 2 | $([ -f "$SPINE_STATE_DIR/phase2_brain_queries.json" ] && echo "Tested" || echo "Not Run") |
| Calendar | 2 | $([ -f "$SPINE_STATE_DIR/phase2_brain_queries.json" ] && echo "Tested" || echo "Not Run") |
| Tasks | 2 | $([ -f "$SPINE_STATE_DIR/phase2_brain_queries.json" ] && echo "Tested" || echo "Not Run") |
| Email | 2 | $([ -f "$SPINE_STATE_DIR/phase2_brain_queries.json" ] && echo "Tested" || echo "Not Run") |
| Cross-App | 2 | $([ -f "$SPINE_STATE_DIR/phase2_brain_queries.json" ] && echo "Tested" || echo "Not Run") |

---

## Validation Files

| File | Location |
|------|----------|
| This Report (MD) | $MARKDOWN_FILE |
| JSON Report | $JSON_FILE |
| Phase 2 Recall | $SPINE_STATE_DIR/phase2_recall_verification.json |
| Brain Queries | $SPINE_STATE_DIR/phase2_brain_queries.json |
| Validation Results | $SPINE_STATE_DIR/validation_results.json |

---

*Report generated by Orion Test Harness*
EOF
}

# Generate JSON report
generate_json() {
    cat > "$JSON_FILE" <<EOF
{
    "reportMetadata": {
        "generated": "$(date -u +"%Y-%m-%dT%H:%M:%SZ")",
        "environment": "${GATEWAY_URL:-not configured}",
        "mode": "$([ "$LIVE_QUERY" = "true" ] && echo "live" || echo "cached")"
    },
    "summary": {
        "totalEvents": $TOTAL_EVENTS,
        "dashboardRecallStatus": "$DASHBOARD_RECALL_STATUS",
        "missingRequired": "${MISSING_REQUIRED:-none}"
    },
    "apps": {
        "browser": {
            "eventCount": ${EVENT_COUNTS[browser]:-0},
            "minimumRequired": ${MINIMUM_EVENTS[browser]},
            "status": "$([ "${EVENT_COUNTS[browser]:-0}" -ge "${MINIMUM_EVENTS[browser]}" ] && echo "pass" || echo "fail")",
            "eventTypes": [
                "browser.session_started",
                "browser.page_visited",
                "browser.scroll",
                "browser.click",
                "browser.tab.created",
                "browser.tab.closed",
                "browser.bookmark.created"
            ]
        },
        "finance": {
            "eventCount": ${EVENT_COUNTS[finance]:-0},
            "minimumRequired": ${MINIMUM_EVENTS[finance]},
            "status": "$([ "${EVENT_COUNTS[finance]:-0}" -ge "${MINIMUM_EVENTS[finance]}" ] && echo "pass" || echo "fail")",
            "eventTypes": [
                "finance.transaction.created",
                "finance.account.synced",
                "finance.balance.updated",
                "finance.category.assigned",
                "finance.plaid.linked"
            ]
        },
        "calendar": {
            "eventCount": ${EVENT_COUNTS[calendar]:-0},
            "minimumRequired": ${MINIMUM_EVENTS[calendar]},
            "status": "$([ "${EVENT_COUNTS[calendar]:-0}" -ge "${MINIMUM_EVENTS[calendar]}" ] && echo "pass" || echo "fail")",
            "eventTypes": [
                "calendar.event.created",
                "calendar.sync.completed",
                "calendar.event.updated",
                "calendar.event.deleted",
                "calendar.reminder.fired"
            ]
        },
        "tasks": {
            "eventCount": ${EVENT_COUNTS[tasks]:-0},
            "minimumRequired": ${MINIMUM_EVENTS[tasks]},
            "status": "$([ "${EVENT_COUNTS[tasks]:-0}" -ge "${MINIMUM_EVENTS[tasks]}" ] && echo "pass" || echo "fail")",
            "eventTypes": [
                "tasks.task.created",
                "tasks.task.completed",
                "tasks.task.updated",
                "tasks.list.created",
                "tasks.subtask.created"
            ]
        },
        "email": {
            "eventCount": ${EVENT_COUNTS[email]:-0},
            "minimumRequired": ${MINIMUM_EVENTS[email]},
            "status": "$([ "${EVENT_COUNTS[email]:-0}" -ge "${MINIMUM_EVENTS[email]}" ] && echo "pass" || echo "fail")",
            "eventTypes": [
                "email.message.received",
                "email.message.sent",
                "email.message.read",
                "email.thread.created",
                "email.attachment.downloaded"
            ]
        }
    },
    "files": {
        "markdownReport": "$MARKDOWN_FILE",
        "jsonReport": "$JSON_FILE",
        "phase2Recall": "$SPINE_STATE_DIR/phase2_recall_verification.json",
        "brainQueries": "$SPINE_STATE_DIR/phase2_brain_queries.json",
        "validationResults": "$SPINE_STATE_DIR/validation_results.json"
    }
}
EOF
}

# Main execution
main() {
    echo -e "${CYAN}Generating Orion Validation Report...${NC}"
    echo ""

    # Initialize counts
    for app in browser finance calendar tasks email; do
        EVENT_COUNTS[$app]=0
    done

    # Load data
    if [[ "$LIVE_QUERY" == "true" ]]; then
        echo -e "${BLUE}Querying live data from Gateway...${NC}"
        for app in browser finance calendar tasks email; do
            query_live_events "$app"
        done
    else
        echo -e "${BLUE}Loading cached results...${NC}"
        load_cached_results
    fi

    # Check for missing events
    check_missing_events

    # Generate reports
    if [[ "$FORMAT" == "markdown" || "$FORMAT" == "both" ]]; then
        generate_markdown
        echo -e "${GREEN}Markdown report:${NC} $MARKDOWN_FILE"
    fi

    if [[ "$FORMAT" == "json" || "$FORMAT" == "both" ]]; then
        generate_json
        echo -e "${GREEN}JSON report:${NC} $JSON_FILE"
    fi

    echo ""
    echo -e "${CYAN}Report Summary:${NC}"
    echo "  Total Events: $TOTAL_EVENTS"
    echo "  Dashboard Recall: $DASHBOARD_RECALL_STATUS"
    echo "  Missing Required: ${MISSING_REQUIRED:-None}"
    echo ""
}

# Run
main "$@"
