#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "=== Installing /agentic Preflight V2 Wrapper ==="
echo ""
echo "Features:"
echo "  - Power flags: --repo, --all, --contracts, --docs"
echo "  - Cross-repo preflight for integration work"
echo "  - Context budgeter keeps prompts sane"
echo ""

# Make all wrappers executable
chmod +x "${SCRIPT_DIR}/claude-agentic" 2>/dev/null || true
chmod +x "${SCRIPT_DIR}/claude-agentic-preflight" 2>/dev/null || true
chmod +x "${SCRIPT_DIR}/claude-agentic-preflight-v2"

# Determine shell config
SHELL_RC="$HOME/.zshrc"
if [[ -f "$HOME/.bashrc" ]] && [[ ! -f "$HOME/.zshrc" ]]; then
    SHELL_RC="$HOME/.bashrc"
fi

# Backup existing config
if [[ -f "$SHELL_RC" ]]; then
    cp "$SHELL_RC" "${SHELL_RC}.backup.$(date +%Y%m%d%H%M%S)"
    echo "Backed up $SHELL_RC"
fi

# Remove old claude function if exists
if grep -q "# Claude Code /agentic" "$SHELL_RC" 2>/dev/null; then
    echo "Removing old /agentic configuration..."
    sed -i.bak '/# Claude Code \/agentic/,/^$/d' "$SHELL_RC" 2>/dev/null || true
fi

# Add new configuration
cat >> "$SHELL_RC" << EOF

# Claude Code /agentic wrapper v2 (Window 16)
# Power flags: --repo <name>, --all, --contracts, --docs
# Context budgeter keeps prompts under AGENTIC_CONTEXT_BUDGET chars
claude() {
    "${SCRIPT_DIR}/claude-agentic-preflight-v2" "\$@"
}

# Optional: tune context budgets
# export AGENTIC_CONTEXT_BUDGET=26000
# export AGENTIC_QUERY_BUDGET=6500
# export AGENTIC_HITS_PER_QUERY=6

# Aliases for explicit modes
alias claude-v1="${SCRIPT_DIR}/claude-agentic-preflight"
alias claude-basic="${SCRIPT_DIR}/claude-agentic"
EOF

echo ""
echo "Added claude() function to $SHELL_RC"
echo ""
echo "=== Installation Complete ==="
echo ""
echo "Run: source $SHELL_RC"
echo ""
echo "Usage Examples:"
echo ""
echo "  # Auto-detect repo, inject protocol + preflight"
echo '  claude "/agentic implement ActivityFeedView"'
echo ""
echo "  # Force specific repo"
echo '  claude "/agentic --repo edge-gateway-worker add consent endpoint"'
echo ""
echo "  # Cross-repo integration mode (contracts + gateway + dashboard + detected)"
echo '  claude "/agentic --all wire consent flow end-to-end"'
echo ""
echo "  # Always pull contracts first"
echo '  claude "/agentic --contracts update EventEnvelope usage"'
echo ""
echo "  # Always pull ecosystem docs first"
echo '  claude "/agentic --docs explain system architecture"'
echo ""
echo "  # Combine flags"
echo '  claude "/agentic --all --contracts --docs ship receipt upload flow"'
echo ""
echo "Fallback modes:"
echo "  claude-v1   - Preflight v1 (no flags, simpler)"
echo "  claude-basic - Protocol only (no preflight)"
