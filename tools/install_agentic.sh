#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "Installing /agentic wrapper..."

# Make wrapper executable
chmod +x "${SCRIPT_DIR}/claude-agentic"

# Add to shell config
SHELL_RC="$HOME/.zshrc"
if [[ -f "$HOME/.bashrc" ]] && [[ ! -f "$HOME/.zshrc" ]]; then
  SHELL_RC="$HOME/.bashrc"
fi

# Check if already installed
if grep -q "claude-agentic" "$SHELL_RC" 2>/dev/null; then
  echo "Already installed in $SHELL_RC"
else
  cat >> "$SHELL_RC" << EOF

# Claude Code /agentic wrapper (Window 12)
claude() {
  "${SCRIPT_DIR}/claude-agentic" "\$@"
}
EOF
  echo "Added claude() function to $SHELL_RC"
fi

echo ""
echo "Installation complete!"
echo "Run: source $SHELL_RC"
echo ""
echo "Usage examples:"
echo '  claude "/agentic implement CoreData Outbox enqueue"'
echo '  claude "/agentic add /v1/consent/get endpoint"'
echo '  claude "/agentic build ActivityFeedView"'
