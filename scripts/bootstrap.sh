#!/usr/bin/env bash
set -euo pipefail

echo "== Ecosystem bootstrap =="

# Ensure directories exist
mkdir -p ~/ecosystem/{repos,rag,docs}
mkdir -p ~/ecosystem/rag/{tools,index,server}

echo "Next:"
echo "- Put your repos under ~/ecosystem/repos/<repo-name>"
echo "- Ensure repo names match your tmux script:"
echo "  ios-finance ios-browser ios-dating ios-social-networking ios-tasks ios-calendar ios-email ios-communication ios-sleep ios-workouts ios-nutrition"
echo "  ios-dashboard edge-gateway-worker brain-platform convex-ingestion-store social-backend suite-contracts"
echo
echo "Then run:"
echo "  ~/ecosystem/rag/tools/tmux_bootstrap_all.sh"
echo "  cd ~/ecosystem/rag && rag index --repo all"
