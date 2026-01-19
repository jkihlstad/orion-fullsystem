#!/bin/bash
# Dashboard Query Events
# Query events by various filters and output in JSON or table format

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLS_DIR="$(dirname "$SCRIPT_DIR")"
source "$TOOLS_DIR/lib/http.sh"
load_env

# Default values
APP_FILTER=""
TYPE_FILTER=""
SINCE="24h"
LIMIT=100
OUTPUT_FORMAT="table"
SHOW_HELP=false

# Parse arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        --app)
            APP_FILTER="$2"
            shift 2
            ;;
        --type)
            TYPE_FILTER="$2"
            shift 2
            ;;
        --since)
            SINCE="$2"
            shift 2
            ;;
        --limit)
            LIMIT="$2"
            shift 2
            ;;
        --json)
            OUTPUT_FORMAT="json"
            shift
            ;;
        --table)
            OUTPUT_FORMAT="table"
            shift
            ;;
        -h|--help)
            SHOW_HELP=true
            shift
            ;;
        *)
            echo "Unknown option: $1"
            SHOW_HELP=true
            shift
            ;;
    esac
done

# Show help
if [[ "$SHOW_HELP" == "true" ]]; then
    cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Query events from the Orion dashboard with various filters.

Options:
  --app <name>       Filter by app (browser, communication, finance, calendar, email, tasks)
  --type <type>      Filter by event type (e.g., pageVisit, messageReceived, transaction)
  --since <period>   Time period to look back (e.g., 1h, 24h, 7d). Default: 24h
  --limit <n>        Maximum number of events to return. Default: 100
  --json             Output as JSON (default)
  --table            Output as formatted table
  -h, --help         Show this help message

Examples:
  $(basename "$0") --app browser --since 1h
  $(basename "$0") --app finance --type transaction --json
  $(basename "$0") --since 7d --limit 50 --table

Multiple filters can be combined. All filters are applied with AND logic.
EOF
    exit 0
fi

# Check admin key
if [[ -z "${ADMIN_API_KEY:-}" ]]; then
    echo "Error: ADMIN_API_KEY not set"
    exit 1
fi

# Convert since to days
parse_since() {
    local since="$1"
    local value="${since%[hHdDwW]}"
    local unit="${since: -1}"

    case "$unit" in
        h|H)
            echo $(( (value + 23) / 24 ))
            ;;
        d|D)
            echo "$value"
            ;;
        w|W)
            echo $((value * 7))
            ;;
        *)
            # Assume hours if no unit
            echo $(( (since + 23) / 24 ))
            ;;
    esac
}

lookback_days=$(parse_since "$SINCE")

# Fetch events
query_path="${PATH_ADMIN_RECENT}?days=${lookback_days}&limit=${LIMIT}"
response=$(http_admin_get "$query_path")
status=$(get_status "$response")
body=$(get_body "$response")

if [[ "$status" != "200" ]]; then
    echo "Error: Failed to fetch events (status: $status)"
    echo "Response: $body"
    exit 1
fi

# Parse events from response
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

# Apply app filter
if [[ -n "$APP_FILTER" ]]; then
    events=$(echo "$events" | jq --arg app "$APP_FILTER" \
        '[.[] | select(.type == $app or .appType == $app or .source == $app)]')
fi

# Apply type filter
if [[ -n "$TYPE_FILTER" ]]; then
    events=$(echo "$events" | jq --arg type "$TYPE_FILTER" \
        '[.[] | select(.eventType == $type or .subType == $type)]')
fi

# Get count
event_count=$(echo "$events" | jq 'length')

# Output based on format
if [[ "$OUTPUT_FORMAT" == "json" ]]; then
    # JSON output
    echo "$events" | jq '.'
else
    # Table output
    echo ""
    echo "Query Results"
    echo "============="
    echo ""
    echo "Filters applied:"
    [[ -n "$APP_FILTER" ]] && echo "  App: $APP_FILTER"
    [[ -n "$TYPE_FILTER" ]] && echo "  Type: $TYPE_FILTER"
    echo "  Since: $SINCE (~$lookback_days days)"
    echo "  Limit: $LIMIT"
    echo ""
    echo "Found: $event_count events"
    echo ""

    if [[ "$event_count" -gt 0 ]]; then
        # Print header
        printf "%-36s | %-12s | %-20s | %-24s\n" "ID" "App/Type" "Event Type" "Timestamp"
        printf "%.36s-+-%.12s-+-%.20s-+-%.24s\n" \
            "------------------------------------" \
            "------------" \
            "--------------------" \
            "------------------------"

        # Print each event
        echo "$events" | jq -c '.[]' | while read -r event; do
            id=$(echo "$event" | jq -r '.id // .eventId // "N/A"' | cut -c1-36)
            app=$(echo "$event" | jq -r '.type // .appType // .source // "N/A"' | cut -c1-12)
            event_type=$(echo "$event" | jq -r '.eventType // .subType // "N/A"' | cut -c1-20)
            timestamp=$(echo "$event" | jq -r '.timestamp // .createdAt // "N/A"' | cut -c1-24)

            printf "%-36s | %-12s | %-20s | %-24s\n" "$id" "$app" "$event_type" "$timestamp"
        done

        echo ""
    fi

    # Summary by type
    if [[ "$event_count" -gt 0 ]]; then
        echo "Summary by App/Type:"
        echo "$events" | jq -r '[.[] | (.type // .appType // .source // "unknown")] | group_by(.) | map({type: .[0], count: length}) | .[] | "  \(.type): \(.count)"'
        echo ""

        echo "Summary by Event Type:"
        echo "$events" | jq -r '[.[] | (.eventType // .subType // "unknown")] | group_by(.) | map({type: .[0], count: length}) | .[] | "  \(.type): \(.count)"'
        echo ""
    fi
fi

exit 0
