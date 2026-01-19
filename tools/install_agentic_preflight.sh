#!/usr/bin/env bash
set -euo pipefail

# Install the preflight-enabled agentic wrapper (Window 15)
# This version auto-injects ecosystem docs + repo indexes + symbols

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "=== Installing /agentic Preflight Wrapper ==="
echo ""

# Make wrappers executable
chmod +x "${SCRIPT_DIR}/claude-agentic"
chmod +x "${SCRIPT_DIR}/claude-agentic-preflight"

# Determine shell config
SHELL_RC="$HOME/.zshrc"
if [[ -f "$HOME/.bashrc" ]] && [[ ! -f "$HOME/.zshrc" ]]; then
    SHELL_RC="$HOME/.bashrc"
fi

# Backup existing config
if [[ -f "$SHELL_RC" ]]; then
    cp "$SHELL_RC" "${SHELL_RC}.backup.$(date +%Y%m%d%H%M%S)"
fi

# Remove old claude function if exists
if grep -q "# Claude Code /agentic" "$SHELL_RC" 2>/dev/null; then
    echo "Removing old /agentic configuration..."
    # Use sed to remove the old block
    sed -i.bak '/# Claude Code \/agentic/,/^$/d' "$SHELL_RC" 2>/dev/null || true
fi

# Add new configuration
cat >> "$SHELL_RC" << EOF

# Claude Code /agentic wrapper with preflight (Window 15)
# Basic: /agentic injects protocol only
# Preflight: /agentic also injects ecosystem docs + repo indexes + symbols
claude() {
    "${SCRIPT_DIR}/claude-agentic-preflight" "\$@"
}

# Alias for explicit basic mode (no preflight)
alias claude-basic="${SCRIPT_DIR}/claude-agentic"
EOF

echo "Added claude() function to $SHELL_RC"
echo ""
echo "=== Installation Complete ==="
echo ""
echo "Run: source $SHELL_RC"
echo ""
echo "Usage:"
echo '  claude "/agentic implement CoreData Outbox"'
echo '  └─ Injects: ecosystem docs + repo index + symbols + protocol + request'
echo ""
echo '  claude-basic "/agentic add consent endpoint"'
echo '  └─ Injects: protocol only (no preflight context)'
echo ""
echo '  claude "regular question"'
echo '  └─ No injection, passes through to claude directly'
echo ""
echo "To regenerate indexes before use:"
echo "  ./tools/gen_all_indexes.sh"
