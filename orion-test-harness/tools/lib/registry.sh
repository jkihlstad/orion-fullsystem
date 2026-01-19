#!/bin/bash
# Registry-driven test discovery
# Reads suite-contracts/registry.json to determine which apps/events to test

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Default registry path (override with REGISTRY_PATH env var)
REGISTRY_PATH="${REGISTRY_PATH:-$SCRIPT_DIR/../../../suite-contracts/registry.json}"

# Known apps and their event types
declare -A APP_EVENT_TYPES

# Load registry from JSON
load_registry() {
    if [[ ! -f "$REGISTRY_PATH" ]]; then
        echo "[registry] Warning: registry.json not found at $REGISTRY_PATH"
        echo "[registry] Using built-in app list"
        use_builtin_apps
        return
    fi

    echo "[registry] Loading from: $REGISTRY_PATH"

    # Parse registry and extract app names with events
    local apps=$(jq -r '.apps // {} | keys[]' "$REGISTRY_PATH" 2>/dev/null || echo "")

    if [[ -z "$apps" ]]; then
        echo "[registry] No apps found in registry, using built-in list"
        use_builtin_apps
        return
    fi

    for app in $apps; do
        # Get first event type for this app as a test event
        local event_type=$(jq -r ".apps[\"$app\"].events[0].type // \"${app}.test\"" "$REGISTRY_PATH" 2>/dev/null)
        APP_EVENT_TYPES["$app"]="$event_type"
        echo "[registry] Registered: $app -> $event_type"
    done
}

# Built-in app list (fallback)
use_builtin_apps() {
    APP_EVENT_TYPES["browser"]="browser.page_visited"
    APP_EVENT_TYPES["communication"]="communication.thread_created"
    APP_EVENT_TYPES["finance"]="finance.transaction_created"
    APP_EVENT_TYPES["email"]="email.received"
    APP_EVENT_TYPES["dashboard"]="dashboard.viewed"
    APP_EVENT_TYPES["sleep"]="sleep.session_recorded"
    APP_EVENT_TYPES["workouts"]="workout.completed"
    APP_EVENT_TYPES["nutrition"]="nutrition.meal_logged"
    APP_EVENT_TYPES["dating"]="dating.match_made"
    APP_EVENT_TYPES["social"]="social.post_created"

    # Calendar event types
    APP_EVENT_TYPES["calendar.session_started"]="calendar.session_started"
    APP_EVENT_TYPES["calendar.permission_granted"]="calendar.permission_granted"
    APP_EVENT_TYPES["calendar.permission_denied"]="calendar.permission_denied"
    APP_EVENT_TYPES["calendar.sync_started"]="calendar.sync_started"
    APP_EVENT_TYPES["calendar.sync_completed"]="calendar.sync_completed"
    APP_EVENT_TYPES["calendar.event_imported"]="calendar.event_imported"
    APP_EVENT_TYPES["calendar.event_created"]="calendar.event_created"
    APP_EVENT_TYPES["calendar.event_updated"]="calendar.event_updated"
    APP_EVENT_TYPES["calendar.event_deleted"]="calendar.event_deleted"
    APP_EVENT_TYPES["calendar.event_locked"]="calendar.event_locked"
    APP_EVENT_TYPES["calendar.event_unlocked"]="calendar.event_unlocked"
    APP_EVENT_TYPES["calendar.event_reschedule_proposed"]="calendar.event_reschedule_proposed"
    APP_EVENT_TYPES["calendar.event_reschedule_approved"]="calendar.event_reschedule_approved"
    APP_EVENT_TYPES["calendar.event_reschedule_applied"]="calendar.event_reschedule_applied"
    APP_EVENT_TYPES["calendar.event_change_blocked"]="calendar.event_change_blocked"
    # Default calendar event type for backward compatibility
    APP_EVENT_TYPES["calendar"]="calendar.event_created"

    # Tasks event types
    APP_EVENT_TYPES["tasks.session_started"]="tasks.session_started"
    APP_EVENT_TYPES["tasks.list_created"]="tasks.list_created"
    APP_EVENT_TYPES["tasks.task_created"]="tasks.task_created"
    APP_EVENT_TYPES["tasks.task_updated"]="tasks.task_updated"
    APP_EVENT_TYPES["tasks.task_completed"]="tasks.task_completed"
    APP_EVENT_TYPES["tasks.task_deleted"]="tasks.task_deleted"
    APP_EVENT_TYPES["tasks.subtask_created"]="tasks.subtask_created"
    APP_EVENT_TYPES["tasks.subtask_completed"]="tasks.subtask_completed"
    APP_EVENT_TYPES["tasks.attachment_uploaded"]="tasks.attachment_uploaded"
    APP_EVENT_TYPES["tasks.ai_priority_generated"]="tasks.ai_priority_generated"
    APP_EVENT_TYPES["tasks.calendar_sync_enabled"]="tasks.calendar_sync_enabled"
    APP_EVENT_TYPES["tasks.calendar_sync_disabled"]="tasks.calendar_sync_disabled"
    APP_EVENT_TYPES["tasks.task_synced_to_calendar"]="tasks.task_synced_to_calendar"
    # Default tasks event type for backward compatibility
    APP_EVENT_TYPES["tasks"]="tasks.task_created"
}

# Check if app is registered
is_app_registered() {
    local app="$1"
    [[ -n "${APP_EVENT_TYPES[$app]:-}" ]]
}

# Get event type for app
get_app_event_type() {
    local app="$1"
    echo "${APP_EVENT_TYPES[$app]:-${app}.unknown}"
}

# List all registered apps
list_registered_apps() {
    for app in "${!APP_EVENT_TYPES[@]}"; do
        echo "$app"
    done | sort
}

# Generate step file for an app (if missing)
generate_app_step() {
    local app="$1"
    local step_num="$2"
    local event_type="${APP_EVENT_TYPES[$app]}"
    local step_file="$SCRIPT_DIR/../spine/step_${step_num}_event_${app}.sh"

    if [[ -f "$step_file" ]]; then
        echo "[registry] Step file exists: $step_file"
        return 0
    fi

    echo "[registry] Generating step file: $step_file"

    cat > "$step_file" << EOF
#!/bin/bash
# Auto-generated step for $app events
# Event type: $event_type

set -euo pipefail

SCRIPT_DIR="\$(cd "\$(dirname "\${BASH_SOURCE[0]}")" && pwd)"
source "\$SCRIPT_DIR/../lib/http.sh"

echo ""
echo -e "\${BLUE}[$step_num] Ingest $app event\${NC}"

EVENT_ID="\$(uuid)"
TS="\$(now)"

BODY=\$(cat <<PAYLOAD
{
    "eventId": "\$EVENT_ID",
    "userId": "",
    "sourceApp": "$app",
    "eventType": "$event_type",
    "timestampMs": \$TS,
    "privacyScope": "private",
    "consentVersion": "current",
    "idempotencyKey": "\$EVENT_ID",
    "payload": {
        "test": true,
        "generatedAt": \$TS
    }
}
PAYLOAD
)

RESP=\$(req_json POST "\$PATH_EVENTS_INGEST" "\$BODY")
STATUS=\$?

if [[ \$STATUS -eq 0 ]] && echo "\$RESP" | jq -e '.ok // .eventId // .data.eventId' > /dev/null 2>&1; then
    store_event_id "$app" "\$EVENT_ID"
    echo -e "\${GREEN}✓ $app event ingested: \$EVENT_ID\${NC}"
    exit 0
else
    echo -e "\${RED}✗ $app event failed\${NC}"
    echo "\$RESP" | jq . 2>/dev/null || echo "\$RESP"
    exit 1
fi
EOF

    chmod +x "$step_file"
}

# Check registry and report missing event types
check_registry_coverage() {
    echo ""
    echo "=== Registry Coverage Check ==="

    local missing=0
    for app in browser communication finance calendar email tasks dashboard sleep workouts nutrition dating social; do
        if is_app_registered "$app"; then
            echo -e "${GREEN}✓${NC} $app: $(get_app_event_type $app)"
        else
            echo -e "${YELLOW}⚠${NC} $app: not in registry"
            ((missing++))
        fi
    done

    if [[ $missing -gt 0 ]]; then
        echo ""
        echo -e "${YELLOW}Warning: $missing apps missing from registry${NC}"
    fi
}
