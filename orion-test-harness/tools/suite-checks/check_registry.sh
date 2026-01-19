#!/bin/bash
# ST-1: EventType Registry Alignment Check
# Validates all event types used in tests are properly registered

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLS_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
HARNESS_DIR="$(cd "$TOOLS_DIR/.." && pwd)"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

# State directory
SUITE_STATE_DIR="/tmp/orion_suite"
mkdir -p "$SUITE_STATE_DIR"

# Registry file path
REGISTRY_FILE="${REGISTRY_FILE:-$HARNESS_DIR/suite-contracts/registry.json}"

# ============================================================================
# Built-in Event Type Registry (fallback if no registry.json)
# ============================================================================

BUILTIN_EVENT_TYPES=(
    "browser"
    "calendar"
    "communication"
    "comm"
    "email"
    "tasks"
    "finance"
    "health"
    "location"
    "notes"
    "files"
    "contacts"
    "social"
    "music"
    "photos"
    "messages"
    "calls"
    "apps"
    "device"
    "calendar.permission_denied"
    "calendar.sync_blocked_by_consent"
    "tasks.ai_insight"
    "browser.visit"
    "browser.search"
)

# ============================================================================
# Parse Arguments
# ============================================================================

VERBOSE=false

while [[ $# -gt 0 ]]; do
    case $1 in
        --registry-file)
            REGISTRY_FILE="$2"
            shift 2
            ;;
        --verbose|-v)
            VERBOSE=true
            shift
            ;;
        --help|-h)
            echo "ST-1: EventType Registry Alignment Check"
            echo ""
            echo "Usage: $0 [options]"
            echo ""
            echo "Options:"
            echo "  --registry-file PATH   Path to registry.json (default: suite-contracts/registry.json)"
            echo "  --verbose, -v          Show detailed output"
            echo "  --help, -h             Show this help"
            exit 0
            ;;
        *)
            echo -e "${RED}Unknown option: $1${NC}"
            exit 1
            ;;
    esac
done

# ============================================================================
# Helper Functions
# ============================================================================

print_header() {
    echo ""
    echo -e "${CYAN}======================================================================${NC}"
    echo -e "${CYAN}  ST-1: EventType Registry Alignment Check${NC}"
    echo -e "${CYAN}======================================================================${NC}"
    echo ""
}

ok() {
    echo -e "${GREEN}[OK]${NC} $1"
}

fail() {
    echo -e "${RED}[FAIL]${NC} $1"
}

warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

# Load registered event types from registry.json or use built-in
load_registry() {
    local -n types_ref=$1

    if [[ -f "$REGISTRY_FILE" ]]; then
        info "Loading registry from: $REGISTRY_FILE"

        # Extract event types from JSON
        while IFS= read -r type; do
            types_ref+=("$type")
        done < <(jq -r '.eventTypes[].type // empty' "$REGISTRY_FILE" 2>/dev/null)

        # Also check for simple array format
        if [[ ${#types_ref[@]} -eq 0 ]]; then
            while IFS= read -r type; do
                types_ref+=("$type")
            done < <(jq -r '.[] // empty' "$REGISTRY_FILE" 2>/dev/null)
        fi

        if [[ ${#types_ref[@]} -eq 0 ]]; then
            warn "Could not parse registry file, using built-in list"
            types_ref=("${BUILTIN_EVENT_TYPES[@]}")
        fi
    else
        info "No registry file found, using built-in event type list"
        types_ref=("${BUILTIN_EVENT_TYPES[@]}")
    fi
}

# Check if event type is registered
is_registered() {
    local type="$1"
    local -n registered_ref=$2

    for registered_type in "${registered_ref[@]}"; do
        if [[ "$type" == "$registered_type" ]]; then
            return 0
        fi
    done
    return 1
}

# ============================================================================
# Main Execution
# ============================================================================

print_header

# Arrays for tracking
declare -a REGISTERED_TYPES=()
declare -a FOUND_TYPES=()
declare -a UNKNOWN_TYPES=()
declare -a UNUSED_TYPES=()

# Load registry
load_registry REGISTERED_TYPES

info "Registered event types: ${#REGISTERED_TYPES[@]}"
if [[ "$VERBOSE" == "true" ]]; then
    for type in "${REGISTERED_TYPES[@]}"; do
        echo "    - $type"
    done
fi

# Scan test files for event types
info "Scanning test files for event types..."

# Find all test files (shell scripts and any test files)
test_files=()
while IFS= read -r -d '' file; do
    test_files+=("$file")
done < <(find "$TOOLS_DIR" -type f \( -name "*.sh" -o -name "*.json" -o -name "*.ts" -o -name "*.js" \) -print0 2>/dev/null)

info "Found ${#test_files[@]} files to scan"

# Extract event types from files
for file in "${test_files[@]}"; do
    # Skip this script and non-test files
    [[ "$file" == "$0" ]] && continue

    # Look for "type": "xxx" patterns (JSON format in tests)
    while IFS= read -r type; do
        # Clean the type
        type=$(echo "$type" | tr -d '"' | tr -d "'" | xargs)
        [[ -z "$type" ]] && continue

        # Check if already found
        local already_found=false
        for found in "${FOUND_TYPES[@]:-}"; do
            if [[ "$found" == "$type" ]]; then
                already_found=true
                break
            fi
        done

        if [[ "$already_found" == "false" ]]; then
            FOUND_TYPES+=("$type")
            if [[ "$VERBOSE" == "true" ]]; then
                echo "    Found: $type (in $(basename "$file"))"
            fi
        fi
    done < <(grep -oP '"type"\s*:\s*"\K[^"]+' "$file" 2>/dev/null || true)

    # Also look for type: "xxx" (YAML/alternative format)
    while IFS= read -r type; do
        type=$(echo "$type" | tr -d '"' | tr -d "'" | xargs)
        [[ -z "$type" ]] && continue

        local already_found=false
        for found in "${FOUND_TYPES[@]:-}"; do
            if [[ "$found" == "$type" ]]; then
                already_found=true
                break
            fi
        done

        if [[ "$already_found" == "false" ]]; then
            FOUND_TYPES+=("$type")
        fi
    done < <(grep -oP "type:\s*['\"]?\K[a-z_.]+" "$file" 2>/dev/null || true)
done

echo ""
info "Found ${#FOUND_TYPES[@]} unique event types in test files"

# Check each found type against registry
echo ""
echo -e "${BLUE}Checking event types against registry...${NC}"
echo ""

for type in "${FOUND_TYPES[@]}"; do
    # Skip common non-event type values
    [[ "$type" == "application/json" ]] && continue
    [[ "$type" == "string" ]] && continue
    [[ "$type" == "object" ]] && continue
    [[ "$type" == "array" ]] && continue
    [[ "$type" == "number" ]] && continue
    [[ "$type" == "boolean" ]] && continue

    if is_registered "$type" REGISTERED_TYPES; then
        ok "Event type registered: $type"
    else
        fail "Unknown event type: $type"
        UNKNOWN_TYPES+=("$type")
    fi
done

# Check for registered types not used in tests
echo ""
echo -e "${BLUE}Checking for unused registered types...${NC}"
echo ""

for registered in "${REGISTERED_TYPES[@]}"; do
    local is_used=false
    for found in "${FOUND_TYPES[@]}"; do
        if [[ "$found" == "$registered" ]]; then
            is_used=true
            break
        fi
    done

    if [[ "$is_used" == "false" ]]; then
        UNUSED_TYPES+=("$registered")
        if [[ "$VERBOSE" == "true" ]]; then
            warn "Registered but not tested: $registered"
        fi
    fi
done

if [[ ${#UNUSED_TYPES[@]} -gt 0 ]]; then
    warn "${#UNUSED_TYPES[@]} registered event types not found in tests"
    if [[ "$VERBOSE" == "false" ]]; then
        info "Run with --verbose to see details"
    fi
fi

# ============================================================================
# Generate Report
# ============================================================================

REPORT_FILE="$SUITE_STATE_DIR/registry_report.txt"

{
    echo "EventType Registry Alignment Report"
    echo "===================================="
    echo "Generated: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
    echo ""
    echo "Summary:"
    echo "  Registered types: ${#REGISTERED_TYPES[@]}"
    echo "  Types found in tests: ${#FOUND_TYPES[@]}"
    echo "  Unknown types: ${#UNKNOWN_TYPES[@]}"
    echo "  Unused registered types: ${#UNUSED_TYPES[@]}"
    echo ""

    if [[ ${#UNKNOWN_TYPES[@]} -gt 0 ]]; then
        echo "Unknown Event Types (add to registry):"
        for type in "${UNKNOWN_TYPES[@]}"; do
            echo "  - $type"
        done
        echo ""
    fi

    if [[ ${#UNUSED_TYPES[@]} -gt 0 ]]; then
        echo "Registered but Unused Types (consider adding tests):"
        for type in "${UNUSED_TYPES[@]}"; do
            echo "  - $type"
        done
        echo ""
    fi

    echo "Found Event Types:"
    for type in "${FOUND_TYPES[@]}"; do
        echo "  - $type"
    done
} > "$REPORT_FILE"

info "Report saved to: $REPORT_FILE"

# ============================================================================
# Summary
# ============================================================================

echo ""
echo -e "${CYAN}======================================================================${NC}"
echo -e "${CYAN}  Registry Check Summary${NC}"
echo -e "${CYAN}======================================================================${NC}"
echo ""
echo "  Registered types:      ${#REGISTERED_TYPES[@]}"
echo "  Types found in tests:  ${#FOUND_TYPES[@]}"
echo "  Unknown types:         ${#UNKNOWN_TYPES[@]}"
echo "  Unused registered:     ${#UNUSED_TYPES[@]}"
echo ""

if [[ ${#UNKNOWN_TYPES[@]} -eq 0 ]]; then
    echo -e "${GREEN}======================================================================${NC}"
    echo -e "${GREEN}  ST-1: PASSED - All event types are registered${NC}"
    echo -e "${GREEN}======================================================================${NC}"
    exit 0
else
    echo -e "${RED}======================================================================${NC}"
    echo -e "${RED}  ST-1: FAILED - ${#UNKNOWN_TYPES[@]} unknown event type(s) found${NC}"
    echo -e "${RED}======================================================================${NC}"
    echo ""
    echo "Unknown types:"
    for type in "${UNKNOWN_TYPES[@]}"; do
        echo "  - $type"
    done
    echo ""
    echo "Add these to suite-contracts/registry.json or verify they are correct."
    exit 1
fi
