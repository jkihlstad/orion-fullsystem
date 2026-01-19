#!/bin/bash
# Generate missing step files for apps in the registry
# Usage: ./generate_missing_steps.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/registry.sh"

echo "========================================"
echo "  Generate Missing Step Files"
echo "========================================"

# Load registry
load_registry

# Define step numbers for each app
declare -A APP_STEPS
APP_STEPS["browser"]="03"
APP_STEPS["communication"]="04"
APP_STEPS["finance"]="05"
APP_STEPS["calendar"]="06"
APP_STEPS["email"]="07"
APP_STEPS["tasks"]="08"
APP_STEPS["dashboard"]="11"
APP_STEPS["sleep"]="12"
APP_STEPS["workouts"]="13"
APP_STEPS["nutrition"]="14"
APP_STEPS["dating"]="15"
APP_STEPS["social"]="16"

echo ""

GENERATED=0
EXISTING=0

for app in "${!APP_STEPS[@]}"; do
    step_num="${APP_STEPS[$app]}"

    if is_app_registered "$app"; then
        generate_app_step "$app" "$step_num"

        if [[ -f "$SCRIPT_DIR/spine/step_${step_num}_event_${app}.sh" ]]; then
            ((GENERATED++)) || true
        fi
    else
        echo "[skip] $app not in registry"
    fi
done

echo ""
echo "========================================"
echo "Generated: $GENERATED step files"
echo "========================================"
