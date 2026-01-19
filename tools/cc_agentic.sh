#!/usr/bin/env bash
set -euo pipefail

# =============================================================================
# cc_agentic.sh - @agentic Workflow Enforcement Wrapper
# Window 82: Orchestrator preamble injection with 5-step workflow
# =============================================================================
#
# This script wraps Claude Code calls to enforce a structured agentic workflow
# when the @agentic tag is detected in the prompt.
#
# Usage:
#   cc_agentic.sh "your prompt here"
#   cc_agentic.sh "@agentic add a new endpoint for user profiles"
#
# Add to ~/.zshrc:
#   alias cc='/path/to/tools/cc_agentic.sh'
#
# =============================================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ORION_ROOT="${SCRIPT_DIR}/.."
REPOS_DIR="${ORION_ROOT}/repos"

# Colors for output
RED='\033[0;31m'
YELLOW='\033[1;33m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# =============================================================================
# Utility Functions
# =============================================================================

info() {
    echo -e "${BLUE}[cc_agentic]${NC} $*" >&2
}

warn() {
    echo -e "${YELLOW}[cc_agentic WARN]${NC} $*" >&2
}

error() {
    echo -e "${RED}[cc_agentic ERROR]${NC} $*" >&2
}

success() {
    echo -e "${GREEN}[cc_agentic]${NC} $*" >&2
}

# =============================================================================
# Detect Current Repo
# =============================================================================

detect_repo() {
    local cwd="$PWD"

    # Check if we're inside the repos directory
    if [[ "$cwd" == *"/repos/"* ]]; then
        echo "$cwd" | sed -n 's|.*/repos/\([^/]*\).*|\1|p'
        return
    fi

    # Try git root detection
    if gitroot="$(git rev-parse --show-toplevel 2>/dev/null)"; then
        basename "$gitroot"
        return
    fi

    echo ""
}

get_repo_root() {
    local repo_name="$1"

    # Check if we're in the repos directory structure
    if [[ -n "$repo_name" ]] && [[ -d "${REPOS_DIR}/${repo_name}" ]]; then
        echo "${REPOS_DIR}/${repo_name}"
        return
    fi

    # Try git root detection
    if gitroot="$(git rev-parse --show-toplevel 2>/dev/null)"; then
        echo "$gitroot"
        return
    fi

    echo "$PWD"
}

# =============================================================================
# Staleness Check
# =============================================================================

check_docs_staleness() {
    local repo_root="$1"
    local docs_index="${repo_root}/docs/index.json"

    # If no docs/index.json exists, skip staleness check
    if [[ ! -f "$docs_index" ]]; then
        return 0
    fi

    # Get the commit hash stored in index.json (if present)
    local stored_commit=""
    if command -v jq &>/dev/null; then
        stored_commit=$(jq -r '.commit // empty' "$docs_index" 2>/dev/null || echo "")
    else
        stored_commit=$(grep -o '"commit"[[:space:]]*:[[:space:]]*"[^"]*"' "$docs_index" 2>/dev/null | sed 's/.*"commit"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/' || echo "")
    fi

    if [[ -z "$stored_commit" ]]; then
        return 0  # No commit tracking in docs, skip check
    fi

    # Get current git HEAD
    local current_head=""
    if [[ -d "${repo_root}/.git" ]] || git -C "$repo_root" rev-parse --git-dir &>/dev/null 2>&1; then
        current_head=$(git -C "$repo_root" rev-parse HEAD 2>/dev/null || echo "")
    fi

    if [[ -z "$current_head" ]]; then
        return 0  # Not a git repo, skip check
    fi

    # Compare commits
    if [[ "$stored_commit" != "$current_head" ]]; then
        error "Documentation is STALE!"
        error "  docs/index.json was generated at commit: ${stored_commit:0:8}"
        error "  Current HEAD is:                         ${current_head:0:8}"
        error ""
        error "Please regenerate docs before running @agentic workflow:"
        error "  cd $repo_root && python3 ${SCRIPT_DIR}/gen_repo_docs.py"
        return 1
    fi

    return 0
}

# =============================================================================
# Refresh Repo Docs
# =============================================================================

refresh_repo_docs() {
    local gen_docs_script="${SCRIPT_DIR}/gen_repo_docs.py"

    if [[ ! -f "$gen_docs_script" ]]; then
        error "gen_repo_docs.py not found at: $gen_docs_script"
        error "This script is required for @agentic workflow."
        error "Please ensure tools/gen_repo_docs.py exists in your Orion Codebase RAG setup."
        return 1
    fi

    info "Refreshing repo documentation..."
    if python3 "$gen_docs_script" 2>&1; then
        success "Repo docs refreshed successfully"
        return 0
    else
        warn "Failed to refresh repo docs (non-fatal, continuing...)"
        return 0
    fi
}

# =============================================================================
# Validate Suite Contracts
# =============================================================================

validate_suite_contracts() {
    local contracts_dir="${REPOS_DIR}/suite-contracts"

    if [[ ! -d "$contracts_dir" ]]; then
        info "suite-contracts not found at $contracts_dir, skipping validation"
        return 0
    fi

    local validate_script="${contracts_dir}/tools/validate_contracts.py"

    if [[ ! -f "$validate_script" ]]; then
        info "validate_contracts.py not found, skipping contract validation"
        return 0
    fi

    info "Validating suite-contracts..."
    if python3 "$validate_script" 2>&1; then
        success "Suite contracts are valid"
        return 0
    else
        error "Suite contracts validation FAILED!"
        error "Please fix contract issues before running @agentic workflow."
        error "Run: cd $contracts_dir && python3 tools/validate_contracts.py"
        return 1
    fi
}

# =============================================================================
# Run RAG Query
# =============================================================================

run_rag_query() {
    local query="$1"
    local rag_script="${SCRIPT_DIR}/rag_query.sh"

    if [[ ! -f "$rag_script" ]]; then
        info "rag_query.sh not found, skipping RAG pre-query"
        return 0
    fi

    info "Running RAG query for context..."
    bash "$rag_script" "$query" 2>&1 || true
}

# =============================================================================
# Compose Orchestrator Preamble
# =============================================================================

compose_orchestrator_preamble() {
    local repo_name="$1"
    local repo_root="$2"

    cat <<'PREAMBLE_EOF'
===== AGENTIC WORKFLOW PROTOCOL =====

You are operating in @agentic mode. You MUST follow this exact 5-step sequential workflow.
Label each section exactly as shown. NO CODE CHANGES until steps (1) and (2) are complete.

(1) RESEARCH
   - Run RAG queries (2-3 different queries covering the task domain)
   - List the top 10 hits for each query with: repo/path + line range
   - Identify authoritative files and repo boundaries
   - Note which repos own which contracts/types
   - Present exact rag_query commands you would run
   - DO NOT propose any code yet

(2) PLAN
   - Provide a numbered step-by-step implementation plan
   - List exact file paths that will be modified (only paths found in RESEARCH)
   - State which repo you are editing and confirm you will NOT edit other repos
   - Define success criteria
   - List tests/validation commands to run
   - If cross-repo changes are needed, note them for HANDOFF

(3) DELEGATE
   Assign conceptual roles for the task:
   - RESEARCH role: gather context, find dependencies, identify call sites
   - CODING role: implement minimal correct changes
   - REVIEW role: verify correctness, check edge cases, ensure no regressions

   For each role, state:
   - What files/areas it focuses on
   - What it should look for or produce

(4) INTEGRATE
   - Verify that endpoints and contracts align across repos
   - Check that eventTypes, payloads, and API contracts are consistent
   - Confirm no breaking changes to public interfaces
   - If contracts must change, generate HANDOFF section instead of editing

(5) DONE
   Final checklist:
   - [ ] All modified files listed with changes summary
   - [ ] Tests run and passing
   - [ ] No changes outside repo boundary
   - [ ] Contract consistency verified
   - [ ] Breaking changes documented (if any)
   - [ ] Follow-up tasks identified

   List any follow-up tasks or known issues.

===== HARD RULES =====

PREAMBLE_EOF

    # Add repo-specific constraints
    cat <<RULES_EOF
RULE 1: NO code changes until RESEARCH and PLAN are complete.
RULE 2: You must NOT propose edits outside: ${repo_root}
RULE 3: Current repo is: ${repo_name}
RULE 4: Cross-repo changes require a HANDOFF section, not direct edits.
RULE 5: Never invent eventTypes or payload fields - use only what exists in suite-contracts.

===== HANDOFF FORMAT (when cross-repo change needed) =====

If you need changes in another repo, output this section:

=== HANDOFF ===
Target Repo: <repo-name>
Reason: <why this change is needed>

Files to Change:
- <file1>
- <file2>

Patch Summary:
- <change 1>
- <change 2>

Tests to Run:
- <test command>
===============

Do NOT attempt to make these changes yourself. The user will run this in the target repo terminal.

===== END PROTOCOL =====

RULES_EOF
}

# =============================================================================
# Main Entry Point
# =============================================================================

main() {
    if [[ $# -eq 0 ]]; then
        echo "Usage: cc_agentic.sh \"your prompt here\""
        echo ""
        echo "Use @agentic tag to trigger orchestrated workflow:"
        echo "  cc_agentic.sh \"@agentic add user profile endpoint\""
        exit 1
    fi

    local prompt="$*"

    # Check if @agentic tag is present
    if ! echo "$prompt" | grep -q "@agentic"; then
        # Not an agentic request, pass through to regular claude
        info "No @agentic tag detected, passing through to claude..."
        exec claude "$prompt"
    fi

    # === @agentic workflow ===
    info "Detected @agentic tag - initiating orchestrated workflow"

    # Detect current repo
    local detected_repo
    detected_repo="$(detect_repo)"
    local repo_name="${detected_repo:-unknown}"
    local repo_root
    repo_root="$(get_repo_root "$detected_repo")"

    info "Current repo: $repo_name"
    info "Repo root: $repo_root"

    # Step 1: Check docs staleness
    info "Checking documentation freshness..."
    if ! check_docs_staleness "$repo_root"; then
        exit 1
    fi

    # Step 2: Refresh repo docs (if gen_repo_docs.py exists)
    if [[ -f "${SCRIPT_DIR}/gen_repo_docs.py" ]]; then
        refresh_repo_docs || exit 1
    fi

    # Step 3: Validate suite-contracts (if it exists)
    if [[ -d "${REPOS_DIR}/suite-contracts" ]]; then
        if ! validate_suite_contracts; then
            exit 1
        fi
    fi

    # Step 4: Run RAG query for initial context
    local cleaned_prompt
    cleaned_prompt="$(echo "$prompt" | sed 's/@agentic//g' | sed 's/  */ /g' | sed 's/^ *//;s/ *$//')"

    if [[ -f "${SCRIPT_DIR}/rag_query.sh" ]]; then
        run_rag_query "$cleaned_prompt"
    fi

    # Step 5: Compose orchestrator preamble
    local preamble
    preamble="$(compose_orchestrator_preamble "$repo_name" "$repo_root")"

    # Step 6: Build full prompt
    local full_prompt="${preamble}

===== USER REQUEST =====
${cleaned_prompt}
"

    # Step 7: Call Claude with composed prompt
    success "Launching Claude with orchestrated workflow..."
    exec claude "$full_prompt"
}

# Run main with all arguments
main "$@"
