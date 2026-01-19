#!/bin/bash
# Dashboard Event Timeline
# Generate event timeline with grouping and failure detection

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLS_DIR="$(dirname "$SCRIPT_DIR")"
source "$TOOLS_DIR/lib/http.sh"
load_env

# Default values
LOOKBACK="24h"
OUTPUT_FORMAT="text"
SHOW_FAILURES_ONLY=false
GROUP_BY="app"

# Parse arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        --since|-s)
            LOOKBACK="$2"
            shift 2
            ;;
        --json)
            OUTPUT_FORMAT="json"
            shift
            ;;
        --text)
            OUTPUT_FORMAT="text"
            shift
            ;;
        --failures)
            SHOW_FAILURES_ONLY=true
            shift
            ;;
        --group-by)
            GROUP_BY="$2"
            shift 2
            ;;
        -h|--help)
            cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Generate an event timeline from the Orion dashboard.

Options:
  --since, -s <period>  Time period to look back (e.g., 1h, 24h, 7d). Default: 24h
  --json                Output as JSON
  --text                Output as formatted text (default)
  --failures            Show only events with delivery failures
  --group-by <field>    Group by: app, hour, type. Default: app
  -h, --help            Show this help message

Examples:
  $(basename "$0") --since 48h
  $(basename "$0") --since 7d --json
  $(basename "$0") --since 24h --failures
  $(basename "$0") --since 24h --group-by hour
EOF
            exit 0
            ;;
        *)
            echo "Unknown option: $1"
            exit 1
            ;;
    esac
done

# Check admin key
if [[ -z "${ADMIN_API_KEY:-}" ]]; then
    echo "Error: ADMIN_API_KEY not set"
    exit 1
fi

# Convert lookback to days
parse_lookback() {
    local lookback="$1"
    local value="${lookback%[hHdDwW]}"
    local unit="${lookback: -1}"

    case "$unit" in
        h|H) echo $(( (value + 23) / 24 )) ;;
        d|D) echo "$value" ;;
        w|W) echo $((value * 7)) ;;
        *) echo $(( (lookback + 23) / 24 )) ;;
    esac
}

lookback_days=$(parse_lookback "$LOOKBACK")

# Fetch events
query_path="${PATH_ADMIN_RECENT}?days=${lookback_days}&limit=1000"
response=$(http_admin_get "$query_path")
status=$(get_status "$response")
body=$(get_body "$response")

if [[ "$status" != "200" ]]; then
    echo "Error: Failed to fetch events (status: $status)"
    exit 1
fi

# Parse events
events=""
if echo "$body" | jq -e '.events' > /dev/null 2>&1; then
    events=$(echo "$body" | jq '.events')
elif echo "$body" | jq -e '.data' > /dev/null 2>&1; then
    events=$(echo "$body" | jq '.data')
elif echo "$body" | jq -e '.[]' > /dev/null 2>&1; then
    events="$body"
else
    events="[]"
fi

total_events=$(echo "$events" | jq 'length')

# Check delivery status for failures
delivery_failures="[]"
if [[ "$SHOW_FAILURES_ONLY" == "true" ]] || [[ "$OUTPUT_FORMAT" == "text" ]]; then
    delivery_response=$(http_admin_get "${PATH_ADMIN_DELIVERY}?days=${lookback_days}" 2>/dev/null) || true
    delivery_status=$(get_status "$delivery_response")

    if [[ "$delivery_status" == "200" ]]; then
        delivery_body=$(get_body "$delivery_response")
        if echo "$delivery_body" | jq -e '.failures' > /dev/null 2>&1; then
            delivery_failures=$(echo "$delivery_body" | jq '.failures')
        fi
    fi
fi

failure_count=$(echo "$delivery_failures" | jq 'length')

# Filter for failures only if requested
if [[ "$SHOW_FAILURES_ONLY" == "true" ]]; then
    if [[ "$failure_count" -eq 0 ]]; then
        echo "No delivery failures found in the last $LOOKBACK"
        exit 0
    fi

    # Filter events to only those with failures
    failure_ids=$(echo "$delivery_failures" | jq -r '.[].eventId // .[].id')
    filtered_events="[]"

    for id in $failure_ids; do
        event=$(echo "$events" | jq --arg id "$id" '.[] | select(.id == $id or .eventId == $id)')
        if [[ -n "$event" ]]; then
            filtered_events=$(echo "$filtered_events" | jq --argjson e "$event" '. + [$e]')
        fi
    done

    events="$filtered_events"
    total_events=$(echo "$events" | jq 'length')
fi

# Generate output based on format
if [[ "$OUTPUT_FORMAT" == "json" ]]; then
    # JSON output with grouping
    case "$GROUP_BY" in
        app)
            grouped=$(echo "$events" | jq 'group_by(.type // .appType // .source // "unknown") |
                map({
                    app: .[0].type // .[0].appType // .[0].source // "unknown",
                    count: length,
                    events: [.[] | {id: .id, type: .eventType // .subType, timestamp: .timestamp // .createdAt}]
                })')
            ;;
        hour)
            grouped=$(echo "$events" | jq 'group_by((.timestamp // .createdAt // "1970-01-01T00:00:00Z")[0:13]) |
                map({
                    hour: .[0].timestamp // .[0].createdAt // "unknown" | .[0:13],
                    count: length,
                    apps: [.[].type // .[].appType // .[].source // "unknown"] | unique
                })')
            ;;
        type)
            grouped=$(echo "$events" | jq 'group_by(.eventType // .subType // "unknown") |
                map({
                    eventType: .[0].eventType // .[0].subType // "unknown",
                    count: length,
                    apps: [.[].type // .[].appType // .[].source // "unknown"] | unique
                })')
            ;;
    esac

    jq -n \
        --argjson events "$grouped" \
        --argjson failures "$delivery_failures" \
        --argjson total "$total_events" \
        --argjson failureCount "$failure_count" \
        --arg lookback "$LOOKBACK" \
        --arg groupBy "$GROUP_BY" \
        '{
            lookback: $lookback,
            groupBy: $groupBy,
            totalEvents: $total,
            deliveryFailures: $failureCount,
            timeline: $events,
            failures: $failures
        }'
else
    # Text output
    echo ""
    echo "==============================================================================="
    echo "                         EVENT TIMELINE                                        "
    echo "==============================================================================="
    echo ""
    echo "Lookback period: $LOOKBACK (~$lookback_days days)"
    echo "Total events: $total_events"
    echo "Delivery failures: $failure_count"
    echo "Generated at: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
    echo ""

    # Group by app
    echo "-------------------------------------------------------------------------------"
    echo "Events by Application"
    echo "-------------------------------------------------------------------------------"

    apps=$(echo "$events" | jq -r '[.[] | .type // .appType // .source // "unknown"] | unique | .[]')

    for app in $apps; do
        app_events=$(echo "$events" | jq --arg a "$app" '[.[] | select(.type == $a or .appType == $a or .source == $a)]')
        app_count=$(echo "$app_events" | jq 'length')

        echo ""
        echo "  $app ($app_count events)"
        echo "  $(printf '%.60s' '------------------------------------------------------------')"

        # Event types for this app
        event_types=$(echo "$app_events" | jq -r '[.[] | .eventType // .subType // "unknown"] | unique | .[]')
        for etype in $event_types; do
            type_count=$(echo "$app_events" | jq --arg t "$etype" '[.[] | select(.eventType == $t or .subType == $t)] | length')
            printf "    %-30s %d\n" "$etype" "$type_count"
        done

        # Most recent event for this app
        latest=$(echo "$app_events" | jq -r 'sort_by(.timestamp // .createdAt) | reverse | .[0] | .timestamp // .createdAt // "N/A"')
        echo "    Latest: $latest"
    done

    # Timeline by hour (last 24 hours or period)
    echo ""
    echo "-------------------------------------------------------------------------------"
    echo "Events by Hour (most recent 12 periods)"
    echo "-------------------------------------------------------------------------------"
    echo ""

    # Group and sort by hour
    hourly=$(echo "$events" | jq -r 'group_by((.timestamp // .createdAt // "1970-01-01T00:00:00Z")[0:13]) |
        map({hour: .[0].timestamp // .[0].createdAt // "unknown" | .[0:13], count: length}) |
        sort_by(.hour) | reverse | .[0:12] | reverse | .[] | "\(.hour):00 | \(.count) events"')

    if [[ -n "$hourly" ]]; then
        echo "$hourly" | while read -r line; do
            count=$(echo "$line" | grep -oP '\d+ events' | grep -oP '^\d+')
            bar_len=$((count > 50 ? 50 : count))
            bar=$(printf '%*s' "$bar_len" | tr ' ' '#')
            echo "  $line $bar"
        done
    else
        echo "  No hourly data available"
    fi

    # Delivery failures section
    if [[ "$failure_count" -gt 0 ]]; then
        echo ""
        echo "-------------------------------------------------------------------------------"
        echo "DELIVERY FAILURES ($failure_count)"
        echo "-------------------------------------------------------------------------------"
        echo ""

        echo "$delivery_failures" | jq -r '.[:10][] | "  Event: \(.eventId // .id // "unknown")\n    Error: \(.error // .reason // "unknown")\n    Time: \(.timestamp // .failedAt // "unknown")\n"'

        if [[ "$failure_count" -gt 10 ]]; then
            echo "  ... and $((failure_count - 10)) more failures"
        fi
    else
        echo ""
        echo "-------------------------------------------------------------------------------"
        echo "No delivery failures detected"
        echo "-------------------------------------------------------------------------------"
    fi

    echo ""
fi

exit 0
