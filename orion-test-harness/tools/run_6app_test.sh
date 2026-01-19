#!/usr/bin/env bash
# 6-App Test Program Runner
# Runs Phase 0 (smoke), Phase 1 (edge apps), Phase 2 (recall)

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

# Source env
source "$SCRIPT_DIR/lib/http.sh" 2>/dev/null || true
load_env 2>/dev/null || true

# Parse args
PHASE=""
APP=""
while [[ $# -gt 0 ]]; do
    case $1 in
        --phase) PHASE="$2"; shift 2 ;;
        --app) APP="$2"; shift 2 ;;
        --help|-h)
            echo "6-App Test Program"
            echo ""
            echo "Usage: $0 [options]"
            echo ""
            echo "Options:"
            echo "  --phase 0|1|2    Run specific phase only"
            echo "  --app NAME       Run specific app only (browser|finance|calendar|tasks|email)"
            echo ""
            echo "Phases:"
            echo "  0 - Smoke (Dashboard + Gateway)"
            echo "  1 - Edge apps (Browser, Finance, Calendar, Tasks, Email)"
            echo "  2 - Dashboard recall verification"
            exit 0
            ;;
        *) echo "Unknown: $1"; exit 1 ;;
    esac
done

# Results tracking
PASSED=0
FAILED=0

run_phase() {
    local phase="$1"
    local script="$2"
    local name="$3"

    echo -e "\n${CYAN}━━━ $name ━━━${NC}"
    if bash "$script"; then
        echo -e "${GREEN}✓ $name passed${NC}"
        ((PASSED++))
    else
        echo -e "${RED}✗ $name failed${NC}"
        ((FAILED++))
    fi
}

# Banner
echo -e "${CYAN}"
echo "╔════════════════════════════════════════════════════════════════╗"
echo "║              ORION 6-APP TEST PROGRAM                          ║"
echo "║  Dashboard | Browser | Finance | Calendar | Tasks | Email      ║"
echo "╚════════════════════════════════════════════════════════════════╝"
echo -e "${NC}"

# Phase 0: Smoke
if [[ -z "$PHASE" || "$PHASE" == "0" ]]; then
    echo -e "\n${YELLOW}═══ PHASE 0: SMOKE TEST ═══${NC}"
    run_phase 0 "$SCRIPT_DIR/phase0-smoke/smoke_dashboard_gateway.sh" "Dashboard+Gateway Smoke"
fi

# Phase 1: Edge Apps
if [[ -z "$PHASE" || "$PHASE" == "1" ]]; then
    echo -e "\n${YELLOW}═══ PHASE 1: EDGE APPS ═══${NC}"

    if [[ -z "$APP" || "$APP" == "browser" ]]; then
        run_phase 1 "$SCRIPT_DIR/phase1-browser/golden_flow.sh" "Browser Golden Flow"
    fi
    if [[ -z "$APP" || "$APP" == "finance" ]]; then
        run_phase 1 "$SCRIPT_DIR/phase1-finance/golden_flow.sh" "Finance Golden Flow"
    fi
    if [[ -z "$APP" || "$APP" == "calendar" ]]; then
        run_phase 1 "$SCRIPT_DIR/phase1-calendar/golden_flow.sh" "Calendar Golden Flow"
    fi
    if [[ -z "$APP" || "$APP" == "tasks" ]]; then
        run_phase 1 "$SCRIPT_DIR/phase1-tasks/golden_flow.sh" "Tasks Golden Flow"
    fi
    if [[ -z "$APP" || "$APP" == "email" ]]; then
        run_phase 1 "$SCRIPT_DIR/phase1-email/golden_flow.sh" "Email Golden Flow"
    fi
fi

# Phase 2: Dashboard Recall
if [[ -z "$PHASE" || "$PHASE" == "2" ]]; then
    echo -e "\n${YELLOW}═══ PHASE 2: DASHBOARD RECALL ═══${NC}"
    run_phase 2 "$SCRIPT_DIR/phase2-dashboard-recall/verify_all_apps.sh" "Dashboard Recall"
fi

# Summary
echo -e "\n${CYAN}════════════════════════════════════════════════════════════════${NC}"
echo -e "                         SUMMARY"
echo -e "${CYAN}════════════════════════════════════════════════════════════════${NC}"
echo -e "  Passed: ${GREEN}$PASSED${NC}"
echo -e "  Failed: ${RED}$FAILED${NC}"

if [[ $FAILED -eq 0 ]]; then
    echo -e "\n${GREEN}✓ ALL 6-APP TESTS PASSED${NC}"
    exit 0
else
    echo -e "\n${RED}✗ SOME TESTS FAILED${NC}"
    exit 1
fi
